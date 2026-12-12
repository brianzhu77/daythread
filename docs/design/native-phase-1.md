# Native app, phase 1: the day

- Author: Claude · 2026-11-25 · status: **written on Brian's word to go on ("进入下个 phase 好吗？主动一点", 2026-11-25).
  He approved the phase and what it holds in `docs/design/native-app.md` §10; the cut into slices and every call
  marked "my call" below are mine, and he has not read this document.** Building starts with slice 1a.
- Parent: `docs/design/native-app.md` (the app's design). This document does not repeat it. Where the two differ,
  this one is newer and says so.
- Facts about the web app and the app as built were read from the code at `6a29b4c8`, not from documents.

## 1. What phase 1 is for

"He opens and closes his day in the app for seven days in a row without opening the web app for day work"
(`native-app.md` §10). Phase 0 shows today's page and nothing can be changed. Phase 1 is everything between that
and the sentence above, and it is too large for one plan.

## 2. The slices

Each slice is planned, built, reviewed and merged on its own, and each ends with something he can use on the
simulator or his phone. The order is mine: first what makes the app answer a tap, then the heart of it (writing),
then what surrounds the day.

| Slice | Holds | He can then |
|---|---|---|
| **1a. Tick, and other days** | A tick drawn at once and kept through offline and a relaunch; what happens when the server holds a change; moving to another day | Tick his to-dos and read any day |
| **1b. Writing** | Text in a cell: typing, Return, Backspace, lists, headings, a new to-do row, Chinese input. The save path: the draft on the device, `save-editor`, and what he sees when the server refuses a save | Write his day |
| **1c. The to-do row** | What a row shows beside its words (due and start dates, "Since", the repeat mark, Reference, Moved to, Blocked by) and its menu (Move, Bring to today, Not today, Cancel, Restore; the web's day row sets no dates, see §11). The notice that carries Undo | Manage a to-do without leaving the page |
| **1d. The morning** | The day draft as bands on today's page (`POST /api/v1/day-draft`, the draft's commands), the Not today list, events and Due soon above the page | Start his day in the app |
| **1e. Tasks, Upcoming, Calendar** | The three screens and the system tab bar that holds them | Plan beyond today |
| **1f. Chips, menus, moving lines** | `@date` chips drawn and made, the `/` and `@` lists, the formatting bar, drag to move lines | Write as he does on the web |
| **1g. The day keeps running** | Reminders scheduled on the device; `run-repeats` on opening | Stop opening the web app |

- 1a is designed in §3 to §8, 1b in §10, 1c in §11 and 1d in §12 (in two parts: above the page, then the day draft), and 1e in §15 (cut in three: Tasks first; 1e.2, the Calendar, in §16). Each later slice gets its own section in this document when its turn
  comes, written against what the earlier slices built, as phase 1 was written against phase 0.
- 1b follows 1a whatever happens. The order after 1b is looked at again then.
- **Changed from `native-app.md`:** it lists Tomorrow in phase 1. The web's Tomorrow block is gone (B76); the day
  draft reads the template's own "Tomorrow" section. Nothing called Tomorrow is built.
- **The tab bar waits for 1e.** A bar whose other tabs are empty would be a control that does nothing.

## 3. Slice 1a: goals, non-goals, anti-goals

**Goals**

1. A tap on a to-do's circle changes it in the frame it is tapped, with a haptic. Nothing waits on the network.
2. A tick made offline is still drawn after the app is quit and opened again, and is sent when the server can be
   reached, without him doing anything.
3. When the server will not apply a change, he is told which one and why, and chooses what happens to it. No change
   disappears silently.
4. He can move to the day before, the day after, any day from a calendar, and back to today.

**Non-goals**

- Cancelling a to-do, its dates, its menu, and Undo (1c). Editing any text (1b).
- A tab bar, and anything on Tasks or the Calendar (1e).
- The next to-do of a repeating to-do drawn before the server makes it (§4).

**Anti-goals**

- A tick that shows unticked for a moment, then ticked.
- A tick that the app shows as done and the server never received, with nothing on screen saying so.
- A second copy of the workspace on the device that can disagree with the first.

## 4. The rules: what the app predicts

**The command.** A tap sends `{ "type": "task-status", "taskId": …, "status": "done" | "open", "today": … }`, the
web's action (`src/domain/types.ts`). A tap on a done to-do sends `open`; on anything else, `done`. A cancelled
to-do's circle is disabled, and a row whose to-do the copy does not hold does nothing, as on the web. `today` is the account's day (the day the app's Today shows), so a tick
at 00:30 in his zone is dated the day his page says it is. The web sends the device's date; the two differ only
when the device is in another zone than the account. My call.

**What the app predicts** is exactly what the server always does for this command (`applyCommand`,
`src/domain/workspace.ts`): on the task row, `status` becomes the new status, `doneOn` becomes `today` when the
status is `done` and otherwise `null`, and `version` goes up by one. Nothing else: not the revision, the receipt or
the Undo slot.

**What it does not predict:** a repeating to-do's next one (a new task, a line on another day's page, the repeat
record), taking that next one back on reopening, and anything a To-dos rule does. The server's reply brings those.
A repeating to-do ticked offline shows as done and its next one appears when the tick is sent. This is the partial
prediction of `native-app.md` §6.

**A command the app cannot predict** (`ensure-day`, `restore-batch`, any it does not know) changes nothing on screen
until the server answers.

**In `DaythreadCore`:**

- `Command` makes the actions as JSON values (`Command.taskStatus(taskId:status:today:)`, `Command.ensureDay(_:)`,
  `Command.restoreBatch(trashId:)`).
- `Workspace.predicting(_ action: JSONValue) -> Workspace` returns the workspace with the predicted rows changed,
  and the same workspace for an action it does not predict or that does not apply (the task is not there).
- `TodoTask.Status` gains `other(String)`: a status this build does not know is kept as written, drawn as an open
  to-do whose circle is disabled, and no longer makes the whole workspace unreadable (carried from phase 0).

**Shared cases.** A new area, `fixtures/core/commands/*.json`, written by `scripts/export-core-fixtures.ts`:

```json
{ "before": <workspace as the browser gets it>, "action": { … }, "rows": { "tasks": ["<task id>"] },
  "after": <the same after the server applied it> }
```

`rows` names the rows the prediction claims. The Swift test holds `before.predicting(action)` to two things: each
named row equals the row in `after`, as JSON text; every other page and task equals `before`. Cases: open to done,
done to open, open to open (only `version` moves), a status of `cancelled` with `today` (`doneOn` stays `null`), a
task that is not there (no rows), and a repeating to-do ticked (the ticked row is claimed; the next to-do in
`after` is not). The last case is the test of "partial".

**`readsBeyond`** is `false` for `task-status` and `true` for everything else the app sends. A tick reads nothing
beyond its row; if a rule fires on it while another device has changed something, the server itself holds it
(`sqlite-repository.ts`, the `rows` rule). Phase 0 sent `true` for everything.

## 5. The engine: one copy, and what is drawn

**One copy, as now.** The engine's copy stays what the server last sent, in memory and in the store. Nothing
predicted is ever stored.

**What is drawn is derived.** `SyncState.workspace` becomes: the server's copy with every pending entry's action
replayed over it through `predicting`, in the order they were made. It is worked out again whenever the copy or the
outbox changes. A held entry is left out, so the page shows what the server has. Because the outbox is stored, the
same derivation after a relaunch draws an offline tick again. This is the web's `predicted()`.

**The frame of the tap.** The engine is an actor and its store writes to disk, so its answer cannot be in the same
frame. `AppModel` therefore keeps the actions it has handed to the engine and not yet seen come back, and what the
screens read is the engine's workspace with those replayed on top, on the main actor, at once:

- `AppModel.tick(taskId:)` works out the status to send from what is drawn now, records the action, plays the
  haptic, and calls `engine.enqueue`.
- `enqueue` returns as soon as the entry is stored and a state containing it has been published. It no longer
  waits for the server. It returns a ticket: a count the engine keeps in memory for its lifetime, one higher for
  each entry accepted, never reset (an entry's stored number restarts when the store is erased, so it cannot serve).
  Every `SyncState` carries the highest ticket given (`enqueued`). `AppModel` drops its own record of an action
  once it knows the ticket and has seen a state with `enqueued` at or past it; it checks both when a state arrives
  and when `enqueue` returns, since either can come first. So there is no moment with the prediction in neither
  place, and none where a record outlives its entry.
- If `enqueue` throws, the entry was not stored: the record is dropped and the circle shows what the copy has.
- Signing out or in drops every record.
- A second tap on the same to-do within 500 ms is dropped, the web's guard against a double tap.

**Sending.** One pass at a time, as now. New in 1a:

- After a pass that ends with an entry it could have sent still pending, for any reason but being signed out
  (no connection, a 5xx, a 429), the engine tries again after 2 s, 5 s, 15 s, then every 30 s (the web's schedule;
  a 429's own wait is used when it is longer), and at once when the system reports the network is back
  (`NWPathMonitor`, from Apple's Network framework). It stops when no entry is left that it could send.
- A `task-status` for a to-do is not sent while an earlier entry for the same to-do is held. Such an entry is
  waiting, not pending: it does not keep the retries going and is not counted in "will be sent". Later slices
  widen this to the web's rule for any two entries that touch the same thing.
- **The only `ensure-day` in the outbox is the engine's own**, for today (the buttons of §6 do not use the
  outbox). A held one is removed, as the web removes its app writes, and asked again after the next load if today
  still has no page. Held `ensure-day` entries left in a store by phase 0 are removed the same way at start.
  Carried from phase 0.
- A launch runs one pass, not two, and a launch with no session logs it at the default level, once. Carried.

**A held change.** `SyncState.held` becomes a list: for each held entry its number, its label, and why. The
server's own reasons are `conflict`, `changed-since` and `maybe-applied`; a refusal's message is sorted into
`gone`, `conflict` or `refused` by the web's patterns (`sendOutbox` in `use-day.tsx`); a 400, and any reason a
phase 0 store holds that is none of these, reads as `refused`. `SyncState` also carries how many entries are
pending and how many are waiting behind a held one. Two new calls: `keep(_ number:)` puts the entry back as
pending on the copy's current revision with no revisions of its own (the web's Keep mine), and
`discard(_ number:)` removes it.

**After the server holds a change, the engine loads the workspace once** in the same pass, before anything else is
sent. The server holding it means the copy is behind, so without the load the page would show what was last loaded,
not what the server has, and Keep mine would be sent on the same old revision and held again. (Found by the review
of the whole slice, 2026-11-25.)

**Merging, not overwriting (Brian, 2026-11-26).** "不是直接覆盖 server data，你要看在离线期间有没有新的本地内容，进行交叉合并."
Neither side replaces the other. What he changed on the device while the server was out of reach is put together
with what changed on the server, by the app, without asking; he is asked only when both changed the same thing in
two different ways. This is a rule for every slice, and it differs from the web, whose Keep mine "is never
automatic" (`outbox.md` §8.3).

- It already holds between rows: a change made offline is sent on the revision it was made on, and the server
  applies it over whatever else changed, unless someone changed the same row.
- For the same row, the app now settles it. When the server holds a tick because the to-do changed elsewhere
  (`conflict` or `changed-since`), the engine loads, as above, and looks at the to-do as the server has it:

  | The to-do on the server | The app |
  |---|---|
  | Already has the status he tapped | Drops his change; there is nothing left to do |
  | Still has the status he tapped it from (so something else about it changed: its words, a date) | Sends his tick again on the loaded revision, once. His status and their change both stand |
  | Has a third status (he ticked it, someone cancelled it) | Holds it and asks, with the menu of §7. This is the one case with no right answer |
  | Is gone | Holds it, with Discard only, as now |

  The status he tapped from is read from the tap itself: a tick to done came from a to-do that was not done, a
  tick to open from one that was done.
- When the server says his tick may already have been applied (`maybe-applied`), the app cannot tell which write
  came last: his tick may have gone in and been undone on another device, and sending it again would undo that
  device's change without a word. So the app only drops it when the server already has the status he tapped, and
  otherwise asks, as before. (Found by the review, 2026-11-26.)
- While this is being settled the tick stays drawn. Nothing is published in which it is undone, unless it ends
  held.
- A tick sent again this way and held a second time is held and asked about; the app does not try a third time.
- Slice 1b applies the same rule to a page's words: lines written on the device and lines changed on the server
  are merged line by line when the save is refused (a three-way merge of the app's own, §10.6; not the web's
  `mergeDraft`), and he is asked nothing.

**A command that is sent and waited for** does not go through the outbox. `perform(action:)` sends it once, after
anything pending has been sent, on the copy's revision, and returns what happened: applied (the reply's changes
are in the copy before it returns), no connection, or refused with the reason. Nothing is stored, so a tap made as
the network drops is not replayed hours later. The buttons of §6 use it. When the server answers that the copy is
behind, the engine loads and sends the command once more; after any other refusal it loads, so "try again" is
tried on what the server has now, as the web resyncs before a retry.

**The network coming back** also asks for one load when the last pass ended offline, whether or not anything is
waiting to be sent, so the offline line does not outlast the outage.

**The label** is the web's (`labelFor`, `src/components/outbox.ts`): a past-tense verb and the name in quotes, cut
to 40 characters with "…". The app makes it for the commands it sends: `ticked "…"` for a tick and whatever
`labelFor` gives for the others. A shared case holds the Swift label to the web's.

**Signing out with changes not sent.** Sign-out first tries one pass. If entries are still pending or held, the
app asks, in a system alert, before erasing them (§7). Carried from phase 0.

**A store that cannot be opened** still falls back to memory. With changes now made on the device, the screen says
so (§7), because a tick made offline would not survive a relaunch. Carried.

**The account's address** is published by the engine in `SyncState` whenever the server has told it (sign-in, and
the account check each launch makes when it is online), so the menu no longer depends on a sign-in in this launch.
A launch that never reaches the server has none. Carried.

## 6. Other days

**One screen, a date.** `TodayViewController` becomes `DayViewController`, holding the date it shows. Changing the
date replaces the page in place; nothing is pushed, so there is no Back.

**Today.** The account's day, moving at the account's midnight, not the device's: a timer for the next midnight in
the account's zone, and a check whenever the app becomes active. While the screen shows today it follows today;
while it shows another day it stays there. Carried from phase 0.

**Controls: the web phone app's arrangement, in the system's components (Brian, 2026-11-26).** He saw two
arrangements of mine and corrected both. Six glass buttons around the title: "尽量简洁，不要一大堆常驻按钮". Then
Previous, Calendar and Next in a bottom toolbar: "前/后一天还是要在顶部的，但是不需要用一个显著的按钮，而是类似 ghost
按钮这种低打扰的就好了。底部的 toolbar 基本上维持和当前移动端一样的布局。整体上还是和现在的 web mobile 差不多，但是使用
原生组件". So where a control goes is the web phone app's answer, and how it looks and behaves is the system's
(`native-app.md` §9 is about the second, not the first).

- **The bottom bar is the system tab bar**: Today, Tasks, Calendar, Pages, and the system's search tab, which the
  system draws as the round button at the end, where the web has its round Search button. The web's fifth place, Tags,
  has no tab yet: on a phone the system's bar holds five items, the search tab included, and a sixth puts Tags and
  Search behind a More tab of the system's (tried on the simulator, 2026-11-26). Which place gives way is Brian's to
  say; until he does it is Tags, the place a search reaches most easily. Until a place is built its tab shows the
  place's name and `Not in the app yet`. This replaces §2's "the tab bar waits for 1e": the bar is there from now, and
  each slice fills a tab.
- **The day's header is the first row of the page**, as on the web: the word `Today`, `Yesterday` or `Tomorrow`
  above the title when it applies; the title ("Wed, Nov 25", the web's wording) with a small chevron, which
  opens the day picker (`UICalendarView`, a dot on each day with something written, the week starting as the
  account has it; future days too); the status line under it when there is one.
- **Previous day and Next day are at the top right, quiet**: two plain chevrons with no capsule around them, in
  the secondary colour. Next is disabled from today on, as on the web. After them, only while a change is held,
  "Not saved"; then a More button (`ellipsis`) whose menu holds the address and "Sign out". There is no account
  button.
- **No Today button on the phone**: the Today tab goes back to today, as the web's does. On a wide screen a plain
  `Today` shows before the chevrons while another day is open, as on the web from 600 px up.
- No swipe between days. The web has none, a horizontal swipe is the system's Back and will be a row's actions in
  1c, and the picker already reaches any day. My call.

**Which page is a day's.** The web's rule (`dayPage` in `src/domain/workspace.ts`): the page of type `daily` with
that date that is not in Trash. Phase 0 looks for the id `day:<date>`, which is wrong twice: it finds a page that
is in Trash, and it misses the page started after one was trashed, whose id is `day:<date>:2`. `Workspace.dayPage`
is corrected, `Workspace.trashedDayPage(_:)` gives the newest one in Trash, and the engine asks for today's page
only when today has neither, as the web does. Shared cases: `fixtures/core/day-page/cases.json`.

**"Something written"** is the web's `writtenDays` (`src/domain/page-tree.ts`): a day's page, not in Trash, that
has content or a page under it. Content (`hasContent`) is any of: a to-do row whose task id does not start
`editor-task:`, a file block with a URL, a smart note, or a line that is not a heading and has words. Ported to
`DaythreadCore` as `Workspace.writtenDays() -> Set<LocalDate>` with shared cases
(`fixtures/core/written-days/cases.json`).

**A day with no page.**

| The day | The app |
|---|---|
| Today, no page and none in Trash | The engine asks the server for it (`ensure-day`), as phase 0 does |
| A past day, no page | "No page for Tuesday, Nov 3" and an "Add page" button (Brian, 2026-11-26: a past day is not "started"; it was "No page for … yet" and "Start this page", the web's words). **The app does not make the page by opening the day**, which the web does. My call: stepping back through a month should not write a month of pages, and each `ensure-day` also ends the server's Undo |
| A future day, no page | "Thursday, Dec 3 hasn't happened yet" and "Create page". The web's lists of what is planned or due that day come with 1e |
| The day's page is in Trash | "Today's page is in Trash." or "The page for Tuesday, Nov 3 is in Trash.", with "Restore" and "Add a new page" |

- These are `UIContentUnavailableConfiguration`s. The buttons send `ensure-day`, or `restore-batch` with the
  page's `trashId` (what the web's Restore sends for a day), with `perform` (§5): the button shows the system's
  activity indicator until it returns. With no connection, or when the server refuses, the state's second line
  reads `Couldn't add a page · try again` (after "Add page" or "Add a new page"), `Couldn't create a page · try
  again` (after "Create page") or `Couldn't restore · try again`, and the button works again.
- A draft page is never shown as a day or counted as one (`Page.isDraft`).

## 7. What he sees

Every string below goes into `docs/design/native-system.md` in the same change.

| State | On screen |
|---|---|
| A tick | The circle fills with the system's symbol replace transition; a light impact haptic; the words dim and strike, as now |
| The circle, to VoiceOver | A button labelled `Complete <the to-do's words>`, the web's label, with the value "done", "cancelled" or "not done" |
| Offline with changes to send | The line under the title: `Offline · showing what was last loaded · 1 change will be sent` (`2 changes will be sent`), the web's words |
| Changes waiting behind a held one | A disabled last line in the held menu: `1 later change waiting` (`2 later changes waiting`), the web's words |
| A held change (only what the app could not merge, §5) | A button appears in the navigation bar (`exclamationmark.triangle`, in the system's red; to VoiceOver, "Not saved"). Its menu has one section per held change, titled with the web's sentence, holding "Keep mine" and "Discard" (destructive) |
| …held because the row changed elsewhere | `Not saved — ticked "Water the plants" was changed elsewhere` · Keep mine · Discard |
| …held because the to-do is gone | `Not saved — "Water the plants" was deleted elsewhere` · Discard |
| …held because something changed since | `Not saved — ticked "Water the plants" · changed since` · Keep mine · Discard |
| …held because it may already be applied | `Not saved? — ticked "Water the plants" may already be in` · Keep mine · Discard |
| …refused for any other reason | `Not saved — can't do this now: ticked "Water the plants"` · Discard |
| Sign out with changes not sent | A system alert: title `2 changes not sent` (`1 change not sent`), buttons "Sign out and discard" (destructive) and "Cancel". My words |
| The store could not be opened | The line under the title: `Changes aren't kept on this device`. My words |

- The held button stays until each change is resolved, on every day, as the web's banner does. It is a button
  with a menu and not a banner because the system has a menu and has no banner (`native-app.md` §9, rule 1). The
  web also links the name to its row; that comes with 1c.
- The account menu is built when it is opened (`UIDeferredMenuElement.uncached`), not on every state change.
  Carried.

## 8. How 1a is checked

- **The rules:** the shared cases of §4 and §6 in `swift test`.
- **The engine:** with the fake transport: a tick is in the published workspace before the transport is asked; an
  offline tick is drawn again by a new engine on the same store; a reply replaces the prediction; two ticks are
  re-derived when the first is answered; a held tick leaves the server's state on screen and holds a later tick
  for the same to-do; keep and discard; the retry schedule with a clock the test owns; sign-out with pending
  changes; a store whose write fails inside a transaction leaves the outbox as it was.
- **The frame:** a unit test taps the circle and reads the cell in the same run-loop turn, with the engine not yet
  answered.
- **The screens:** UI tests on the simulator against the seeded local servers: tick and untick; tick offline,
  relaunch, see it done, come back online, see it sent; previous, next, calendar, Today; a past day with no page.
  The seed gets one to-do per test that changes it, since the tests share a server.
- **His data:** the Debug build against production, as phase 0 was: a tick made in the app is done on the web,
  and one made on the web is done in the app after a refresh. He signs in himself.

## 9. Not in 1a, recorded so it is not lost

- `/api/v1/saves` has no `expectedOwner`; a block key the app adds lands after `children`. Both before 1b sends a
  save.
- Opening a day ends the server's Undo (`ensure-day` clears the slot even when the page exists). 1c's Undo must
  not offer what the server no longer holds.
- The web keeps a ticked row in place for a second in lists that drop done rows. That is for Tasks (1e); a day
  page keeps its rows.
- Row spacing, chips as text, cell polish: with 1b, when the cells are rebuilt for typing.
- A kept entry does not learn the revisions of entries acknowledged after it (it keeps its early place in the
  queue). Harmless for a tick; before a slice puts an entry that reads beyond its rows in the outbox, it must.
- `writtenDays()` reads every day's document on the main actor each time the calendar opens (0.18 s for 730 days
  in a Debug build on the Mac). Cache it per revision, or work it out off the main actor, with 1e's Calendar.
- "Sign out" shows nothing while it waits for its one pass; on a network that hangs that is the request's timeout.
- Carried unchanged from phase 0 and still open: an entry whose reply the app cannot read, or that the server
  answers with a 5xx every time, blocks every entry behind it, with no way to discard it; nothing is sent while
  the app is suspended; the Mac build has no way to refresh and cannot keep a session under its current signing;
  today's page that cannot be made shows a blank page with no words; the day title has no year.

## 10. Slice 1b: writing

- Written 2026-11-26 from the code at the head of the three changes after 1a, and from two fact sheets read out of
  the web app and the Swift app. Brian has not read it. Every call is mine unless it names him.

### 10.1 Goals, non-goals, anti-goals

**Goals**

1. He taps a line of a day page and types. The words appear as he types them, with no stutter, and Return,
   Backspace and the typed shortcuts do what they do on the web.
2. Chinese input never splits a line, loses a character or doubles one.
3. What he writes is on the device the moment he writes it and is saved on its own. Writing done offline is still
   there after the app is quit, and is saved when the server can be reached.
4. When the page changed on the server while he wrote, his lines and the server's are merged line by line, by the
   app, without asking (Brian, 2026-11-26, §5 "Merging, not overwriting").
5. A page saved by the app opens in the web app with nothing missing, and the reverse.

**Non-goals**

- Making `@date` chips, page links, `/`, `@` and `[[` lists, the formatting bar, bold and the other styles from the
  keyboard, moving lines by drag (1f). A chip or link already in a line is kept and drawn as now.
- Selecting across lines, and pasting anything but plain text.
- Nesting from the phone's keyboard. Tab and Shift-Tab work from a hardware keyboard and on the Mac; the phone gets
  its buttons with the formatting bar (1f).
- Undo of a split, a join or a deleted row (1c, with the notice). Undo of typing inside one line is the text
  view's own.
- Pages that are not days (phase 2).

**Anti-goals**

- A keystroke that waits on the network, the store or a redraw of the list.
- A save that replaces what the server has, or a load that replaces what he wrote.
- A line the web then shows differently from how the app showed it.

### 10.2 The page while it is edited

**One editable document per open page**, in `DaythreadCore`, with no UIKit: the page's blocks as a tree, and the
operations of §10.3 as pure functions that return the new tree, where the caret goes, and the rows whose to-dos
were let go. The screen draws from it and the engine saves from it.

**What is written back.**

- A block he did not touch is written exactly as it was read. A block whose words he changed keeps its id, type and
  props; only `content` changes.
- A block is written with its keys in the web's order: `id`, `type`, `props`, `content`, `children`. Phase 0 put a
  key the app added after `children`; fixed here, before the first save is sent.
- A block the app makes gets a lowercase UUID, as the web's do, and the props BlockNote writes for that type:

  | Type | `props` as written |
  |---|---|
  | paragraph, bulletListItem, numberedListItem | `{"backgroundColor":"default","textColor":"default","textAlignment":"left"}` |
  | heading | the same three, then `"level":N,"isToggleable":false` |
  | quote | `{"backgroundColor":"default","textColor":"default"}` |
  | divider | `{}`, and no `content` key |
  | task | `{"taskId":"editor-task:<block id>","role":…,"planDate":…}`: `plan` and the page's date on a day page, `reference` and `""` otherwise |

  These come from BlockNote 0.56's source and from pages the web saved; they cannot be made by the fixtures script,
  which has no editor, so they are constants with a test each, and a comment saying where they were read.
- The web rewrites every block's props to its defaults the next time it saves the page. That is the web's doing
  and changes nothing he sees.

**Words.** A line's `content` becomes a typed list of runs for editing: text with its styles, a link holding runs,
and a token for anything else (a date chip, a page reference, an item this build does not know). Typing inside a
run keeps the run's styles; typing between two runs takes the styles of the one before the caret. A token is one
position wide in the line: it can be deleted, and it cannot be typed into. Whatever the app does not understand in
a run or an item is kept as it was read and written back. A line break inside a run (`\n`, the web's
Shift-Return) is kept and drawn; the app does not make one.

### 10.3 The keys

The web's rules, read from its editor (BlockNote 0.56's keyboard handling and the app's own handlers in
`page-editor.tsx`). Where the web has a rule, the app has the same one, so a page behaves the same in both.

| Key | Where | What happens |
|---|---|---|
| Return | in or at the end of a paragraph, bullet, numbered item or quote | The line splits. The first half keeps its id; the second is a new block after it: the same type for a list item, a paragraph otherwise. Lines nested under it go with the second half |
| Return | at the start of a line that has words | An empty line goes in above (a list item for a list item, a paragraph otherwise); the line itself is untouched |
| Return | in a heading | The words after the caret become a paragraph below |
| Return | on an empty list item | It becomes a paragraph at the same depth |
| Return | on an empty nested paragraph | It moves out one level |
| Return | in or at the end of a to-do's words | A new to-do after it and everything nested under it, holding the words after the caret, with its own `taskId`. Styles are kept in both halves (the web drops them; that is not a rule worth copying) |
| Return | at the start of a to-do that has words | An empty to-do goes in above; the row and its to-do are untouched. **Not as the web**, which leaves the old to-do with no words and moves the words to a new one, so a done or dated to-do would lose its words |
| Return | on an empty to-do | It becomes a paragraph; no to-do is made |
| Backspace | at the start of a bullet, numbered item, quote, heading or to-do | It becomes a paragraph; words and nested lines stay. A to-do lets go of its to-do (below) |
| Backspace | at the start of a paragraph | It joins the line above: that line's id, type and props stay and the words are added to it; lines nested under the lower one move up a level. If the line above is empty and of the same kind, the lower line takes its place instead and keeps its id |
| Backspace | at the start of a paragraph under a block that holds no words (an image, a database, a placeholder) | Nothing, if the paragraph has words; if it is empty it is removed |
| Backspace | at the start of a line with words under a divider | The divider is removed |
| Backspace | on an empty line under a divider | The line is removed |
| Backspace | at the start of a line under a synced block or a database | Nothing. The web joins it into the synced block's last line, which would write it into every page showing that block |
| Backspace | on a to-do with no words | The row is removed |
| Tab | hardware keyboard, and the Tab key of an iPad's software keyboard | The line moves under the line before it, with its own nested lines. Not on a heading, not right under a heading, not on the first line of its group, and not under a block the app does not draw the inside of (a database, a synced block, an image): the line would vanish, or be written into a shared block |
| Shift-Tab | hardware keyboard | The line moves out one level; the lines after it at its old level come under it, as on the web |
| `# `, `## `, `### `, `- `, `* `, `1. `, `[] `, `> ` at the start of a paragraph | | The line becomes that kind, keeping its id, depth and nested lines. `7. ` starts a numbered list at 7 (`"start":7` in its props, as the web stores it). Backspace straight after puts the characters back. Inside a to-do they are just characters |
| `---` on a line of its own | | The line becomes a divider and the caret goes to an empty paragraph after it |

- **The caret** goes where the web puts it: the start of the second half after a split, the joining point after a
  join, the same place in the words after nesting.
- **A to-do let go.** When a to-do's row leaves the page, the server decides what becomes of the to-do, as it
  does for the web: it goes to the to-dos' Trash unless it still has a row on another page. The save names the
  rows he removed one at a time (`singleDeleteIds`) in exactly the web's two cases: Backspace on an empty to-do,
  and Backspace turning the page's first line from a to-do into a paragraph. The screen keeps naming such a row
  while it is still absent from the page, across a redraw and across a merge (the server settles a row as removed
  one at a time only if the save that removes it says so), and forgets it when the row is back or another page
  is opened.
- **A new to-do can be ticked at once**, offline too. The server will make its to-do under the row's own
  `taskId` when the save lands, so the app draws it as an open to-do from the draft, and a tick on it waits in the
  outbox behind that page's save (`native-app.md` §7: one ordered queue). The web cannot tick it until the save
  lands; an app whose point is working offline should.
- **While an input method is composing**, none of these run: Return commits the composition and nothing else.

### 10.4 The cells

- A line's words are a `UITextView` on TextKit 2 in the row's cell, not scrolling, sized by its content. It is
  added to the cell as the circle is, because a view inside the list's content view gets no touches (found in 1a).
  Bullets, numbers, the quote bar and the circle stay as they are.
- A tap in a line puts the caret there. A tap in the empty space under the last line puts it at the end of the
  last line when it is one he can type in (an empty one too), or in a new paragraph when the page ends with a
  block that takes no caret.
- **Typing touches one row.** A keystroke changes that line in the document and lets the text view lay itself
  out. The list is told a row's height changed only when it did. Nothing else is redrawn, and nothing is awaited.
- **Input methods come first** (`native-app.md` §7). While a text view holds marked text: its row is never
  reconfigured or reloaded; nothing from outside (a load, a save's answer, a merge) changes its words; no shortcut
  is looked for; and what is being composed is not yet the document. When the composition ends the line is read
  once. Anything that arrived for that row meanwhile is applied then.
- **What arrives from outside** while he writes (the answer to his own save, a load) changes only rows whose
  block really changed, and the row holding the caret keeps its caret.
- **The keyboard.** The list follows the system's keyboard layout guide, so the line being typed is never under
  it, and dragging the list down dismisses it. The toolbar of §6 is under the keyboard while it is up.
- The Mac build takes the same code: a hardware Return, Backspace, Tab and the arrow keys moving from one line to
  the next at the top and bottom of a line.

### 10.5 The draft and the save

**Who holds the words.** The open page's document lives with the screen, on the main actor, and only the screen
changes it. The engine stores and sends; it never rewrites a page he is typing in. So a keystroke can never meet a
copy of itself coming back, and nothing computed a moment ago can overwrite what he typed since.

**The draft.** Each change is handed to the engine, which writes it to the store at once, as that page's draft
under his account: the document; the page it started from (its text and its key); the rows he removed; and, while
a save is on its way, exactly what was sent and under which operation: the whole action as first sent, because
the server recognises a repeated operation only when its action is the same, timestamps included (the revision
it is sent on is outside the action and is the copy's at each send). A crash or a
quit loses nothing. This is a new kind of row in the store, added with a migration that keeps what the store
already holds.

- **The page a draft started from is the page he typed on**, which the screen tells the engine with his first
  change, never the engine's copy at the moment the change arrives: a load can land between the keystroke and the
  engine, and a draft that took the newer page as its start would be sent over another device's words. One
  exception, for the same reason turned round: when his last save has just landed and removed its draft, a
  keystroke that was already on its way still names the page from before that save. The screen's words always
  come from what it last sent, so such a keystroke starts from what that save sent, not from the older page;
  otherwise the line he is typing in would be merged with itself and doubled.

- A draft belongs to its account. Day pages and their template lines have the same ids in every account, so a
  draft is never drawn, merged or sent under another one. It is kept, out of sight, until its own account is back;
  signing out asks first, as for any change not sent. A sign-out removes the drafts of the account signing out,
  and only when he chose to discard them; it never removes another account's (my call: an account that never
  returns leaves its unsent words on the device, neither drawn nor sent, which costs less than erasing words
  nobody was asked about).

**What is drawn.** Where a page has a draft, the workspace the engine publishes has the draft's document for that
page, and an open to-do for each new to-do row that has words. So every screen and a relaunch show what he wrote.

**The save** is the web's command through the route phase 0 made for it:
`POST /api/v1/saves` with `{ operationId, expectedRevision, expectedOwner, action }`, the action being
`{ "type": "save-editor", "pageId", "expectedContent", "document", "singleDeleteIds", "today", "at" }`.

- `expectedContent` is the key of the page the draft started from: the web's `pageContentKey`, a hash of the
  stored text, ported to `DaythreadCore` and held to the web's by shared cases.
- `expectedRevision` is the copy's revision when the save is sent, not when he typed.
- `expectedOwner` is new and optional on the route (the one server change of this slice): a save made under one
  account is refused under another, as a command already is, and the engine then loads and stops, as for a command.
- **One save per page is on its way at a time.** Until it is answered, the same document goes again under the same
  operation id, however much he has typed since. The server answers a repeated operation with what it answered
  the first time, so a save that landed while its answer was lost is recognised, not sent as a second change.
  Newer words wait for the answer, then go as the next save.

**When.** 450 ms after the last change, as on the web; at once when he leaves the day, when the app leaves the
foreground, and when the network returns. What an input method is still composing is never in the document, so
it is never saved; words already committed are saved on the same schedule while he composes the next ones.

**In a pass** the saves go in the same queue as the outbox, each in the order it was made, so a tick on a to-do
that exists only in a draft is sent after that draft's save. A save's answer is applied to the copy as a
command's is. Then:

- If he typed nothing since it was sent, the draft is removed and the page is the server's.
- If he did, the draft stays. When the server's page is what was sent, the draft now starts from it and his
  newer words go as the next save. When the server changed what he sent (it marks a new to-do's row as planned
  for the day, and stamps links), the draft starts from what was sent, and the server's page and his newer words
  are put together by the merge of §10.6.

### 10.6 When the page changed on the server

**Brian's rule (§5): neither side replaces the other, and he is not asked.** It applies when a save is refused
because the page changed, when a load brings a changed page while a draft is waiting, and when a save's answer
comes back to newer words. In each, three versions are known: the page the draft started from, his draft, and
the page as the server now has it. The app merges them line by line, by line id.

**This is not the web's "Load latest".** The web's `mergeDraft` was written for a button he presses rarely: it
starts from the server's page and adds each line he touched as a copy below it, brings back what he deleted, and
turns a changed to-do into a bullet. Run without being asked, it would double the line he is typing in at every
merge. The app's merge is a three-way merge, written for running unasked, in `DaythreadCore`, with no TypeScript
twin. The web keeps its button until it is given the same merge; the parity list says so.

| The line | In the merged page |
|---|---|
| Changed only by him | His |
| Changed only on the server | The server's |
| Changed by both to the same words | Those words, once |
| Changed by both, differently | The server's stays, and his words go in as a new line right below it. Nothing of either is lost, and the one place where the app cannot know which he wants is on the page for him to see, not in a dialog |
| Added by him | After the line it followed in his draft, or the nearest line before that which still exists |
| Added on the server | Where the server has it |
| Deleted by him, untouched on the server | Deleted |
| Deleted by him, changed on the server | The server's line stays |
| Deleted on the server, untouched by him | Deleted |
| Deleted on the server, changed by him | His words go back in where the line was |

- **What "changed differently" means.** A line is its kind, each of its properties, and its words, and each is
  merged on its own: a line conflicts only when the same one of these was changed by both to different values.
  The server changes what he sends (it marks a new to-do's row as planned for the day, and stamps links), and he
  keeps typing while a save is on its way; if the whole line were compared, his words would be doubled under a
  to-do he had just typed. A stamp the server puts on a link inside the words is not a change of words: his words
  stand and take the stamp.
- **To-dos.** A to-do's row is a line like any other, and its `taskId` travels with it. When both changed a
  to-do's words, the server's row keeps the to-do and his words go below it as a plain line: one to-do must not
  become two. For the same reason, when the server deleted a to-do's row and he changed its words, his words go
  back in where the row was as a plain line, without the `taskId`: a to-do removed elsewhere does not come back
  because he was typing in it (my call; what it costs is making that line a to-do again by hand).
- **Nesting and order.** If only one side moved or nested lines, that side's arrangement is kept and the other's
  words and added lines are fitted into it. If both rearranged, the server's arrangement is kept and his words,
  additions and deletions are applied to it; his rearrangement is the one thing given up, and it is the rarest.
- **What must always hold**, and is tested as such: merging with an unchanged server page gives his draft
  exactly; merging an unchanged draft gives the server's page exactly; when both made the same change the result
  is that change; and every line's words that either side wrote and the other did not delete are in the result.
- **Who runs it.** The screen, at a moment when no input method is composing, with the document as it is then,
  and it becomes his draft on the server's page and is saved. For a page that is not open, the model runs it on
  the stored draft. The engine only says that a draft is behind the server's page and holds the save until the
  merge has run.
- **Two devices both writing** each merge against what the other saved, and the page settles: a line both typed
  in differently ends as two lines, once.
- The line under the title reads `Latest loaded · your changes are below their lines` (the web's words) until he
  types again, only when some line was changed by both, differently. Otherwise nothing is said.

**When a save cannot be taken at all.**

| The server says | The app |
|---|---|
| nothing (no connection, a 5xx, a 429) | Keeps the draft and tries again on the schedule of §5 and when the network returns |
| "Saved elsewhere…" (something in the workspace changed since the copy was loaded) | Loads. If this page is as it was, sends the same save once more; he sees nothing. If the page changed, merges |
| "Page changed elsewhere…" | Loads and merges |
| the page is gone, or is in Trash | Keeps the draft and does not save into a page he cannot see. The "Not saved" button of §7 offers "Copy draft" and "Discard draft" |
| the document is not acceptable (it never should be) | The same: keeps the draft, offers "Copy draft" and "Discard draft", and does not send it again until he changes it (and once more at the next launch) |

**What he sees otherwise.** Nothing while a save is on its way or has landed. Under the title, only when it
matters: `Offline · saves when you're back`; `Not saved yet · trying again`; `Couldn't save · draft kept`. These
are the web's words.

### 10.7 How 1b is checked

- **Shared cases** from the TypeScript: the content key (CJK, emoji, a page with a synced block); saves
  (`before`, `action`, `after`: typed words; a new to-do with words, which the server makes a to-do with the
  row's own id; a to-do's words deleted; a row removed, whose to-do goes to Trash; a row removed whose to-do has
  a row on another page; a page holding a synced block and a database block the app did not touch; a stale key
  refused; the same operation sent twice, answered the same).
- **The merge**, in Swift alone: each row of §10.6's table; the four things that must always hold, over many
  generated pages; a to-do changed by both ends as one to-do and a line; nested lines under each rule; a merge of
  a merge (two devices) settles.
- **The keys:** one test per row of §10.3 on the document alone, with the caret; each block kind as first and
  second half; nested lines following the right half.
- **What is written:** a document typed into by the app is accepted by the server's own `save-editor` in a shared
  case; an untouched block is byte for byte as read; a new block has the props of §10.2.
- **The engine:** a draft is in the store before the call returns and is drawn by a new engine on the same store;
  the save goes 450 ms after the last change with a clock the test owns; a retry carries the same operation id;
  "Saved elsewhere" resends once; a save whose answer was lost is sent again as it was and recognised; a draft
  behind the server's page is held until merged; the answer to a save while he typed more leaves his newer words;
  a tick on a to-do typed offline is sent after its page's save; a draft is never drawn or sent under another
  account; sign-out counts drafts; a store written by 1a opens
  and keeps its workspace and outbox.
- **The cells:** typing changes the document and only that row; marked text is never reconfigured, never read
  early, and Return during it only commits (driven through the text view's own marked-text calls); a load during
  composition is applied after it; the caret survives an outside change to another row.
- **The screens:** UI tests on the seeded local servers: type a line, see it on the server; type offline,
  relaunch, see it, come back, see it saved; Return and Backspace; a to-do typed and then ticked; a page changed
  on the server while he typed is merged. Chinese is typed with the simulator's Pinyin keyboard if a UI test can
  drive it; if it cannot, that check is his, by hand, and the plan says so.
- **Feel:** the time from a keystroke to the list laid out again, on a page of 300 lines and, for comparison, of
  10. Measured on 2026-11-26 on the iPhone 17 simulator (the median of five runs of 50 keystrokes each):
  **7.0 ms on 300 lines, 2.7 ms on 10**. The budget is one and a half times each (10.6 ms and 4.0 ms), enforced
  where the machine is known (`DAYTHREAD_FEEL_BUDGET=1`; CI only measures). What grows with the page, from a
  profile: the page is written out whole on every keystroke for `onChange`, and parsed again by the screen and by
  the engine when they draw the draft. It is well inside a frame today; these are the places to work on if a
  longer page ever is not.
- **His data:** as before, by him: a line typed in the app is on the web, and one typed on the web is in the app.

### 10.8 Not in 1b, recorded

- Document-wide Undo. A split, a join and a removed row cannot be undone in 1b; the text view's own undo is cleared
  when the structure changes, so it can never put back words that are no longer that line's.
- `receipt.renamed` (the server renames a line whose id another page holds). It cannot arise from what 1b can do
  (no paste of lines); if it arrives, the page is merged as a changed page.
- A repeating to-do ticked while the next day's page has a draft: the server writes that page, and the draft is
  merged at its next save.
- Every save takes the server's one Undo slot, as on the web. 1c's Undo must know.

## 11. Slice 1c: the to-do row

Written 2026-11-26, against what 1a and 1b built and against the web as it is (`row-actions.tsx`,
`page-editor.tsx`'s `EditorTask` and `rowAct`, `dates.ts`, `carried.ts`, `use-day.tsx`), and read once by a
builder before the plan. §2 said this slice holds "its menu (Move, Bring to today, Not today, Cancel, Restore,
dates)". **The web's day row has no item that sets a date**: Start and Due are set in the To-dos database only.
So dates are shown here and set nowhere yet; setting them comes with Tasks (1e).

### 11.1 Goals, non-goals, anti-goals

**Goals.** A to-do's row on a day page shows what the web's shows beside its words, and he can do to it what the
web's row menu does, without leaving the page: move it to another day, bring it to today, set it aside, cancel
it, restore it. After each, a notice says what happened and offers Undo while the server can still undo it.

**Non-goals** (each recorded in §11.8): the repeat editor and the "Blocked by" picker (their marks are shown, not
changed); Copy, Copy link to line, Comment; opening a blocker's line; the notice after a tick; moving or setting
aside while offline; the system's own undo (shake, three fingers, ⌘Z) for a row action.

**Anti-goals.** A row action that loses words he has typed and not saved. An Undo button that the server will
refuse for a reason the app already knows. A row so full of marks or buttons that its words are hard to read on
a phone, or that moves while he types. An action he triggers by accident while typing or scrolling.

### 11.2 What a row shows

The words are the row, as now. What the web puts at the line's end, the app puts on **one quiet line under the
words**, as the system's own Reminders does for a date and a repeat (footnote size, the secondary colour): on a
phone the web's end-of-line group wraps under the words anyway when they are long, and a row whose words keep
their full width reads better. What is shown, its words and its order are the web's (my call on the placement;
the alternative is the same group at the trailing end of the first line).

In this order, separated by ` · `, each only when it applies, and only on an **open** to-do unless noted:

| Mark | Words | When |
|---|---|---|
| Cancelled | `Cancelled` | the to-do is cancelled (the only mark such a row has) |
| The date tag | the web's `taskDateTag`: `Due today`, `Due tomorrow`, `Due Sun`, `Due Wed 12/2`, `Was due Mon`, `Due that day`, `Start tomorrow`, `Start Mon · Due Sun 12/6`, `Unscheduled` | it has a Due or a Start date (the web's rules, case for case, held to the web's by shared cases). The whole tag is the system's red when the Due date has passed |
| Since | `Since Nov 3` (with the year when it is not this one) | a plan row on **today's** page of a to-do carried seven days or more (the web's `carriedSince`) |
| The repeat mark | the `repeat` symbol; read by VoiceOver as the web's `Repeats every week` | it is a repeat's current to-do |
| Reference | `Reference` | the row is not the to-do's plan. **Regular width only**: the web hides it on a phone |
| Moved to | `Moved to Fri 11/27` | a plan row whose to-do is now planned on another day. **Regular width only**, as on the web |

- **Blocked by** is a line of its own under that one, as on the web: `Blocked by Buy paint`, or `Blocked by 2`
  for several. It is words only in this slice.
- **A done row** shows none of these (the web drops them the moment it is ticked), a cancelled row only
  `Cancelled`; except `Reference`, which the web keeps on a reference row whatever its status. A to-do typed and not saved yet has no dates, repeat or blocker, so it shows none.
- **A reference row of an open to-do** has the web's quiet `Plan for today` button at its trailing end (a plain
  button, caption size, the secondary colour), on every such row as on the web (also when the to-do is already
  planned today; only the swipe leaves the action out then, as the web's phone bar does). It is the only control
  a row gains, and it is on the web's phone row too.
- A paused to-do has no look of its own on a day page, as on the web (its plan row is gone).
- The marks are read from the workspace as drawn (with drafts and queued ticks), so they follow what he sees.
  They move with the app's today at midnight.
- Dates are worded as the web words them (`en-US`, the Gregorian calendar), whatever the device's language, as
  every other string of the app is English.
- **VoiceOver**: the marks are one element of their own after the line's words (`Due tomorrow, Since Nov 3,
  Repeats every week, Blocked by Buy paint`); the circle keeps its label.
- At the largest text sizes the marks line wraps; nothing is cut.

### 11.3 The row's actions

**What can be done** is the web's `rowMenu`, case for case (held to it by shared cases):

| The row | Actions, in order |
|---|---|
| done, or not on a day page | none (the circle reopens a done one) |
| cancelled (on any day) | `Restore` |
| open, on a past day | `Bring to today` |
| open, a reference row, today or later | `Plan for today` (unless planned today) · **Another day** · `Cancel task` |
| open, a plan row, today or later | `Tomorrow · Fri, Nov 27` (today's page only, unless planned tomorrow) · the off item · **Another day** · `Cancel task` |

- The off item is `Not today` on today's page, `Not on Fri` on a later day, and `Remove from Fri` when the to-do
  is planned on another day than this row's.
- **Another day** is a group titled so, with the web's `anotherDayOptions` (`Tomorrow`, `This weekend`, `Next
  week`, less the page's own day and less a `Tomorrow` already shown above), each as `This weekend · Sat 11/28`,
  then `Pick date…`.
- `Cancel task` is the one destructive item.
- A to-do typed and not saved yet has the actions of its row too: the action saves it first (§11.4).

**Where they are.** The web's phone app has a handle on the caret's line that turns the bottom bar into the
row's actions; it has that because a web page has no swipe. The app adds **no control to a row**: a button on
the caret's row would take width from its words or move them when the caret arrives. It uses what the system
gives a list's row and a button, as a trial on the simulator showed they behave on rows whose words are a text
view (2026-11-26):

- **A trailing swipe on a to-do row**, as in Mail and Reminders: the actions the web's phone bar puts first,
  then `More`. On today's plan row: `Tomorrow`, the off item, `More`. On a later day's plan row: the off item,
  `More`. On a reference row: `Plan for today` (when it applies), `More`. On a past day: `Bring to today`. On a
  cancelled row: `Restore`. `More` opens the system's action sheet with the rest in the web's order (the
  Another day options, `Pick date…`, `Cancel task` as its destructive item). No full-swipe action: a swipe that
  runs on never does anything by itself, and a short sideways flick only shows the buttons. A leading swipe
  stays the system's Back. So a to-do can be moved without bringing the keyboard up.
  **The row being typed in has no swipe**: the system would take the keyboard away to open it, and a flick
  while typing would do that by accident.
- **A touch and hold on the row's circle** opens all of the row's actions as one system menu (the button's own
  menu), in the web's `⋯` order, with **Another day** as a titled group; a tap still ticks. This is how the row
  being typed in is reached on a phone, and on the Mac a click and hold or a secondary click on the circle does
  the same. (Before this a long press on the circle ticked when released; it no longer does.)
- **⌘/** with a hardware keyboard opens the same menu for the caret's row at the caret, as on the web (the
  system's edit menu, which a key may open).
- **VoiceOver**: the same actions are custom actions of the line.
- `Pick date…` opens the system's calendar (`UICalendarView`, as the day picker of 1a: a popover on a wide
  screen, a sheet on the phone), days before today not selectable; choosing a day moves the to-do there and
  closes it.

**Not used, and why** (the trial): the list's own context menu. On a row whose words are a text view a touch
and hold on the words opened it in place of the caret, and with the caret in the row it appeared together with
the text's own Select menu. A touch and hold on the words is the text's.

### 11.4 What an action sends, and when

| Action | Command |
|---|---|
| `Tomorrow`, an Another day option, a picked date | `{ type: "plan-task", taskId, date, from: <the page's day>, today }` |
| `Bring to today`, `Plan for today` | `{ type: "plan-task", taskId, date: today, today }` (no `from`: a past row stays as history) |
| the off item | `{ type: "not-today", taskId, date: <the page's day>, onlyThisDay: true }` |
| `Cancel task` | `{ type: "task-status", taskId, status: "cancelled", today }` |
| `Restore` | `{ type: "task-status", taskId, status: "open", today }` |
| Undo | `{ type: "undo", targetOperationId }` |

**A row action is sent and waited for; it is not queued and not drawn ahead** (the engine's `perform`, as 1a's
"Add page"). The web draws a move ahead by running the server's own code in the browser; the app has no such
code, and a move rewrites two pages (the day template, the place to-dos go, nesting). Drawing that ahead would
put pages the app guessed under the drafts of 1b, which are merged against the page they started from. So, in
one pass of the engine:

1. Anything being composed in the list is committed first, and words not yet handed to the engine are.
2. What is queued goes first, as always: ticks, then the saves of drafts. So a to-do typed a moment ago exists
   on the server before it is moved, and a tick on it is not undone by the move's answer.
3. **If the page the row is on still has a draft after that** (offline, behind the server's page, stuck), the
   action is not sent: a move must not rewrite a page under words that are not on it yet.
4. The command is sent on the copy's revision (a stale copy is loaded and the command sent once more, as
   `perform` already does). Its answer changes the copy, and the screen takes the page as an outside change, as
   it takes any (§10.5). A new day page the server made for the move arrives with the answer.
5. When the row that holds the caret leaves the page, **the caret goes to the end of the line above and the
   keyboard stays**; rows nested under a row that left stay, as the server leaves them.
6. If he types meanwhile, his words become a draft on the page as it was, and the merge of §10.6 puts them on
   the page as it now is.
7. If step 3 stops it, or the command fails or is refused, nothing changes and the notice says `Not done · your
   text is kept` (the web's words), with no Undo.

- What it costs: **moving, setting aside, cancelling and restoring need a connection** in this slice; a tick
  does not (1a). Recorded in §11.8.
- **One action at a time on a page.** While one is out, the row it was made on is drawn dimmed and the page's
  other row actions do nothing; typing and ticking go on.
- `today` in a command is the app's today (the account's time zone, as 1a decided), where the web sends the
  device's day.
- A move to a day whose page has a draft of its own: the server writes that page, and the draft is merged when
  it is next saved or opened (§10.6).

### 11.5 The notice, and Undo

**The notice** is one line of words with at most one button, floating at the top of the screen under the
navigation bar, where the web's phone app shows its notices. iOS has no system component for it; it is a small
view of the app's own on the system's material, as quiet as the status line. One at a time: a new one replaces
the one showing. It leaves after 8 seconds (`Undone` after 4, a failure after 6), or when he swipes it up. With
VoiceOver running it is announced, it does not leave on a timer while it has a button, and `Undo` is also an
accessibility action of it. It never covers the line being typed (it is at the top; the keyboard is at the
bottom).

**Its words are the web's**, composed by the app as the web composes them:

| After | Words |
|---|---|
| a move | `Moved to Fri, Nov 27` |
| `Bring to today`, and `Plan for today` from the swipe or the menu | `On today` |
| the row's own `Plan for today` button | `Planned for today` |
| the off item, when the to-do was set aside | `Not today — won’t carry over` on today's page; `Not on Fri 11/27` on another day; then ` · due Fri still tracked` when it has a Due date |
| the off item, when only a stale row left (the receipt's message begins `Removed from`) | `Removed from Fri · still planned for Mon` (the day it is planned for, read after the answer) |
| `Cancel task` | `Cancelled`, then ` · Next Mon, Dec 7` when the receipt names exactly one next to-do of a repeat (with the year when it is not this one) |
| `Restore` | `Restored` |
| Undo, done | `Undone` |
| Undo, refused because something changed since | `Can't undo · changed since` |
| Undo, failed for any other reason | `Couldn't undo · your text is kept` |
| an action that failed or was not sent | `Not done · your text is kept` |

**Undo is the server's**: one slot, holding the workspace as it was before the newest command; `undo` puts all of
it back and is refused once anything later has been applied. Every save of typed words takes the slot, and so
does a tick. So:

- The notice has `Undo` only while **nothing of his is waiting to be sent** (no draft, no queued change) **and**
  the copy says the server's slot is still this action's, at the copy's own revision. When any of that stops
  being so (he types, he ticks, a change from another device arrives, a day page is made), the button leaves the
  notice and the words stay until their time is up. **The app never shows an Undo it already knows the server
  would refuse.** This is the web's rule too: typing after an action ends its Undo.
- `Undo` is sent and waited for like an action. If the server still refuses (a change the app had not heard of),
  the notice says `Can't undo · changed since`.
- There is no Undo once the notice is gone, and none after a relaunch. There is no redo, as on the web.
- An undo is whole: it also takes back what a rule or a repeat did in that command, and a day page the move
  made, as on the web.

### 11.6 What is built

- **The web**: nothing changes in what it does. The functions the app must match are pure, but several live
  where the fixture script cannot load them (`.tsx` files that import React; expressions written inline in
  `rowAct`; private helpers of `page-editor.tsx`). They are moved, or written out as functions, in `.ts` files
  beside their callers, which then call them; the web's own tests must still pass. The fixture script runs with
  a fixed time zone, because `dates.ts` reads the device's.
- **`DaythreadCore`** (pure, each held to the web's by shared cases in `fixtures/core`): date arithmetic and the
  web's date words; a to-do's dates and the day it was made; `plannedOn` (the newest day page holding a plan row
  of it), kept per workspace so that a keystroke does not read every page again; the date tag; the server's day
  drafts as far as `carriedSince` needs them, `carriedSince` and its label; repeats (which to-do is a repeat's
  current one, the rule's words); blockers in force and their words; the row's menu model and Another day's
  options; the notices' words; the commands `plan-task`, `not-today`, `undo`, written as the web writes them.
- **`DaythreadSync`**: `perform` answers with the receipt and the operation's id, and can be told the page a
  command must not overtake (step 3 of §11.4); the state publishes the server's Undo marker. (And the leftover
  of 1b: the "trying again" mark is forgotten when the engine changes account.)
- **`DaythreadEditor`**: a to-do row draws its marks; the trailing swipe, the context menu, ⌘/, the
  accessibility actions; `Plan for today`; the caret going to the line above when its row leaves. The list
  reports an action to its host and does nothing else: it knows no commands.
- **`DaythreadUI`**: the action's steps of §11.4; the notice; the action sheet and the date picker; Undo.

### 11.7 How 1c is checked

- **The Core, against the web**: shared cases generated by running the web's own functions: the date tag (every
  row of the examples in the web's behaviour, on today's, a past and a future page); `carriedSince` (the cases
  of the web's own tests); the repeat words; blockers in force; `rowMenu` for each kind of row on a past day,
  today and a future day, and Another day on each weekday; each notice's words; each command's text equal to
  the web's action, and `plan-task` (to a day with a page and to one without), `not-today` (set aside, and a
  stale row only) and `undo` applied by the server's own code in a case, pages included.
- **The engine**: `perform` gives the receipt and the operation's id; a command told not to overtake a page is
  not sent while that page has a draft, and is sent after the draft's save in the same pass; the Undo marker
  follows the copy; an undo refused is reported as refused.
- **The row**: each mark drawn when it applies and not otherwise, at the largest text size and in landscape;
  the swipe's actions per kind of row; the context menu's items, in order, per kind of row; typing in a row with
  marks still redraws nothing else, and the swipe never starts while he selects text; the caret goes to the line
  above when its row leaves, with the keyboard up.
- **The screen** (hosted, the test server): an action waits for unsaved words to be saved first; it is not sent
  when the page's draft cannot be saved; the row leaves; typing during an action is merged; a failure says so
  and changes nothing; the notice's words; Undo puts the row back; Undo leaves the notice when he types, when he
  ticks, and when the slot moves; a refused undo says so; a second action replaces the first notice.
- **On the simulator** (the seeded servers, with a to-do that has dates, one that repeats, one blocked, one
  carried, one cancelled): move to tomorrow from the swipe and see it on tomorrow's page and on the server;
  Not today; Cancel and Restore; Undo; `Pick date…`.
- **His data**, by him: a to-do moved in the app is moved on the web, and the marks on his real rows match the
  web's.

### 11.8 Not in 1c, recorded

- Moving, setting aside, cancelling and restoring while offline (a row action is waited for). If he needs it,
  it is drawn ahead and queued in a later slice, with the pages it guesses kept apart from drafts.
- Setting a Start or a Due date (the web's day row cannot either); with Tasks (1e).
- The repeat editor and the "Blocked by" picker; tapping a blocker to open its line. Their marks are shown.
- Copy, Copy link to line, Comment, Delete line as menu items (Backspace removes a line).
- The notice after a tick (`Task completed · Next Mon, Dec 7`): a tick is queued and may be answered much
  later; the next to-do appears on its day's page when the answer arrives.
- The system's undo gestures and ⌘Z for a row action; the text view's own undo is the line's.
- `Reference` and `Moved to` on a phone (the web hides them there too).
- A sign that an action is taking long (the row is dimmed; nothing says "working").

## 12. Slice 1d: the morning

Written 2026-11-27 against the web as it is (the survey: every string and rule below was read from the code and
the running phone layout) and the app after 1c. The slice table promised "the day draft as bands on today's
page, the Not today list, events and Due soon above the page". Two things the table did not know:

- **`POST /api/v1/day-draft` does not exist.** The web calls a server function (`prepareDayDraft`), which
  stores nothing: it answers with a `set-draft` command that the client then sends like any other. The route
  has to be written, over the same function.
- **The slice is two things of very different size.** What sits above the page is read from the workspace the
  app already holds, and needs one existing command. The day draft needs a new route, the port of the web's
  draft readings, six commands, rows in the list that are not lines of the page, and its own notices.

So 1d is built and merged in two parts, each of which he can use: **1d.1, above the page** (§12.1 to §12.6),
then **1d.2, the day draft** (§13, written when 1d.1 was in, as each slice was written against what the one
before it built).

### 12.1 Goals, non-goals, anti-goals (1d.1)

Goals: on today's page he sees, above the page and under the title, what the web's phone layout shows there:
today's events in one line, the to-dos that are due or started (`Due soon`), and the to-dos he set aside
(`Not today · N`), which he can bring back or plan for another day. On any other day's page he sees that day's
`Due soon`. Every word and every rule is the web's.

Non-goals: the day draft's line and bands (1d.2); the rows the web draws under the `Events` heading for events
written on other pages (they are rows that are not lines of the page: 1d.2 brings that kind of row); making or
editing a `@date` chip (1f); anything on Tasks (1e).

Anti-goals: a fact that disagrees with the web's for the same workspace; anything here costing a keystroke
(the facts are not read on the typing path); a list above the page that pushes the page off the screen with no
way to fold it; a control that restyles a system one.

### 12.2 What is shown, and when

In this order under the day's title and the status line, each absent when it has nothing to show (the strip
then takes no room). The draft's line of 1d.2 will sit above them, directly under the title, as on the web.

| Part | Shown on | Holds |
|---|---|---|
| The events line | today, when today has an event | The first two events, each `10:30 AM Standup with Lu` (the title alone when it has no time; `Untitled event` for no words), joined by ` · `; `All day` added when there is exactly one event and it has no time; then `+N more` when there are more than two |
| `Due soon` | today and any past day, page or no page; a later day only when it has a page | Every open to-do with words whose Due or Start date is that day or earlier and that has no row on that day's page; each with its date tag |
| `Not today · N` | today | Every open to-do with words that he set aside; each with its date tag, a `Bring back` button and a menu |

- **Where it shows** follows the web: the strip is there whenever the day is not a later day without a page,
  so also above "No page for …" and above today's page in Trash. (The web's screen for a later day without a
  page, with that day's planned and due to-dos, is not in the app: left out, recorded.)
- **An event** is a `@date` chip in a line of any page that is not in Trash, not a template and not a day
  draft. The same chip (`eventId`) in two lines is one event, read from the line on the newest day page, else
  the first in the workspace's page order. Its title is the line's words with each chip read as one space, a
  page link as that page's title (`''` when the page is gone), runs of white space (JavaScript's `\s`) made
  one space, trimmed. A day's events are ordered all-day first, then by the time's text; ties keep the order
  in which each event's id was first met walking the pages. Times are worded `10:30 AM`, `3 PM`. This is the
  web's `chipEvents`, `dayEvents` and `shortTime`.
- **`Due soon` is not a window.** It is "due or started by this page's day": on today an overdue to-do stays
  until it is done and a Due date next week does not show. The order is the workspace's own, with no limit.
  A to-do he set aside is in it too.
- **`Not today`** is every to-do set aside, whenever that was (`paused` has no date), in the workspace's
  order. It is folded when the page opens; the fold is forgotten when he leaves today or the list empties.
- **The date tag** is the web's `taskDateTag` with the planned day (slice 1c's `DateTag`), worded against
  today and the page's day: `Due today`, `Was due Thu`, `Start today`, `Due that day` on another day's page,
  `Unscheduled` for a to-do with no dates and no planned day. It is empty for a to-do with no Due date, no
  Start date of today or later, and a planned day, which is the usual case for one that was carried and then
  set aside; the row then shows its words alone. Nothing in the strip is red: the web's strip does not mark a
  passed date (a row does).
- In `Due soon`, a to-do he set aside reads `Not today · <tag>`, and `Not today` alone when its tag is empty.
  (The web writes `Not today · ` with nothing after the dot there; that is corrected on the web in this
  slice's web pull request, the one place it changes what the web shows.)
- "Today" is the app's today (the workspace's time zone, as in 1a), not the device's clock. The web uses the
  device's local date; the two agree unless the device is in another zone than the account.

### 12.3 How it looks

The web's phone layout, with the system's parts (rule: the system component, configured, never restyled):

- The three parts are one view under the title's stack, inside the page's header, so they scroll away with the
  title. It is written in SwiftUI (the app's sign-in screen already is), because these are SwiftUI's stock
  parts and the page's list is not touched: a plain `Button` with a `Label` (the `calendar` symbol) for the
  events line; a `GroupBox` titled `Due soon`; a `DisclosureGroup` titled `Not today · N` whose rows hold the
  words, the tag, a bordered `Bring back` button and a `Menu` under the ellipsis symbol (spoken `More for
  <words>`).
- **The menu** is one group titled `Another day`: `Tomorrow · Sat 11/28`, `This weekend · Sat 11/28`,
  `Next week · Mon 11/30` as the weekday gives them (the web's `anotherDayOptions`, none left out here), then
  `Pick date…`.
- **A row's words wrap; its tag never does**, and the tag goes under the words when the two do not fit on a
  line, as on the web. The events line is one line, cut with an ellipsis; `+N more` and the chevron are never
  cut. Everything follows the text size. A `Not today` row's button and menu sit under its words, as on the
  web's phone layout.
- The view takes the header's full width inside the rows' own margins, at every width; nothing invents a
  narrower column.
- The view is hosted by a hosting controller that is a child of the day screen. Its height is its own
  (`sizingOptions`), and every change of it (the fold opening, a row leaving, the text size) tells the list
  to lay the header out again. The fold's state lives outside the view, so re-hosting keeps it.
- **A change of the strip's height never moves the line he is typing in**: while a line holds the keyboard,
  the list's offset is moved by the change, so his line stays where it is on the screen.

### 12.4 What a tap does

- **The events line** scrolls the page to its heading titled `Events` (top level, trimmed, any case) when the
  page has one. With no such heading it is words, not a button. (On the web it is always a button that
  scrolls to the events rows or the heading; the rows come with 1d.2.)
- **A `Due soon` row** does nothing, as on the web.
- **`Bring back`** sends `plan-task` with the to-do, today as its date and as `today`, and no `from`. The
  server plans it for today as `planOn` does (a row it already has on today's page becomes its plan row;
  otherwise a new row at the day's insert place), and it is no longer set aside. The notice is `On today`,
  with `Undo`.
- **A day from `Another day`** sends the same command with that date, and no `from`. The notice is
  `Moved to Sat 11/28` (the short form: this notice is worded differently from a row's `Moved to Sat, Nov 28`,
  as on the web), with `Undo`. `Pick date…` opens the calendar a row's `Pick date…` opens (nothing selected,
  no day before today); today can be picked, and then it is `Bring back` (`On today`). The calendar opens from
  the menu's button.
- These are sent as a row's actions are (§11.4): his unsaved words of today's page first, then the command,
  waited for; nothing is drawn ahead; a failure says `Not done · your text is kept` and changes nothing; `Undo`
  follows §11.5. Offline they are not done (the web draws them ahead; recorded).
- **One action at a time for the whole screen**: while a row's action or one of these is out, every control
  of the strip is disabled, the acting row's words are drawn in the tertiary colour, and the page's rows
  start no action either. The screen holds this as one state, with where the action came from (a row of the
  page, an item of the strip; a band in 1d.2).
- After the calendar closes, the choice is sent only if the to-do is still in the list (still open, still set
  aside), as a row's is checked.
- When today has no page to write (it is in Trash, or is still being made), `Bring back` and `Another day`
  are disabled while the page is being made, and otherwise sent with no page to wait for.
- A row leaves `Not today` when the state that holds the answer arrives, not before.

### 12.5 What is built (1d.1)

- **Web (its own pull request)**: the pure pieces the shared cases need move out of the components into
  `.ts` functions the web then calls: the events line's words, `shortTime`, the `Events` heading rule, the
  `Due soon` list for a page (with its on-page filter) and each row's tag words, the `Not today` rows, and
  the strip's two notices. `scripts/export-core-fixtures.ts` gains the cases: a day's facts (which to-dos,
  the order, each tag, the empty tag, one set aside, another day's page, a day without a page), events (a
  chip on a template or in Trash; one id in two lines; ties; a title with a chip, a page link and odd white
  space; a page with one unreadable line, where the app reads less than the web), the line's words, the
  notices, and `plan-task` without `from` applied by the server's own code. The one visible change:
  `Not today` instead of `Not today · ` for an empty tag.
- **Core**: events (`DateMention` keeps its event id; the title reader), collected in the pass that already
  builds the to-do index, so no document is read twice for them; `DayFacts` (the three parts as values:
  strings and to-do ids, nothing of UIKit or SwiftUI), equatable; the strip's notices; `Command.planTask`
  without `from`.
- **UI**: `DayFactsView` hosted in the day's header as §12.3 says; `DayFacts` worked out from the index the
  screen already builds for each drawn workspace (also when the day has no page), and handed to the view only
  when it differs; `AppModel` gains "plan a to-do that is not a row of the page" with the notice's words given
  (so that `N more open` of 1d.2 reuses it); the screen's one-action state and the action's origin, used by
  the rows too; `Undo` for an action that has no row.
- **Editor**: `scroll(toRow:)`, and keeping the typed line in place when the header's height changes.

### 12.6 How 1d.1 is checked, and what is left out

- **Core**, against the web's own functions through the shared cases listed above.
- **The screen** (hosted, the test server): the parts appear and go with what the workspace holds and with the
  day, also on a day without a page; the words and tags; `Bring back` waits for unsaved words, sends
  `plan-task` without `from`, says `On today` and offers `Undo`; a day from `Another day` and from the
  calendar, today included; a failure changes nothing; one action at a time across the strip and the page's
  rows; a choice made after the to-do left the list sends nothing; the header's height follows the fold and
  the line being typed in stays where it is; an account change empties the strip.
- **Cost**: the time from a state arriving to the strip's facts being ready, on a workspace with 3,000
  to-dos, 300 pages, 200 chips, 100 to-dos set aside and 100 due, is measured and recorded (not a budget
  yet); the typing budget is run with the strip on screen. If a state costs too much on his data, the remedy
  is to keep what each page contributes to the index between states (a page's document rarely changes).
- **On the simulator** (the seeded server gains events, a to-do set aside, one due, one started, placed so
  the earlier tests do not meet them): the three parts, light and dark and at the largest text size; bring
  back and undo; another day.
- **His data**, by him: the strip on his real today against the web's.
- Left out, recorded: the events rows under `Events` (1d.2); the web's screen for a later day without a page;
  these actions offline; a tap on a `Due soon` row (the web has none); remembering the fold; limits or "more"
  for long lists (the web has none; seen on his data and decided then).

### 12.7 The day draft

The day draft has its own section, §13, written when 1d.1 was in.

## 13. Slice 1d.2: the day draft

Written 2026-11-27 against the web as it is (the survey `web-facts-1d.md`, sections 1 to 3 and 6) and the app
after 1d.1, and checked against the code by a builder before the plan (four corrections came of it: the route's
404, when `Couldn’t draft` shows, what holds `set-draft` back, and the empty row under the caret). On the web,
when he opens today's page the app asks the server for the day's draft once; what comes back is drawn inside the
page as suggestions he applies or skips one at a time, or all at once. This slice brings that to the app.

It is about twice the size of 1d.1, and one part of it reaches the typing path. So it is built and merged in
parts, each of which he can use, after a narrow spike (§13.5) that the plan waits for:

- **1d.2a, the draft** : the route, the readings, asking, the draft's line under the title, the suggestions as
  rows in the page, Apply, Skip, Apply all, Dismiss, their notices and Undo. A suggestion that would fill an
  empty row is drawn after that row.
- **1d.2b, the draft among his typing**: a suggestion drawn in the place of the empty row it would fill, the
  hold of suggestions that arrive while he types, and `N more open`.
- **1d.3, moving from the draft and the events rows** (§13.9, an outline): `Move to` from the `Skipped` notice,
  `Another day` on a suggestion he skipped on earlier days, and the rows under `Events` for events written on
  other pages. 1d.2 already reads and shows everything those need; 1d.3 adds their controls and commands.

§13.1 to §13.8 describe 1d.2a and 1d.2b together; where a rule belongs to 1d.2b it says so.

### 13.1 Goals, non-goals, anti-goals (1d.2)

Goals: on today's page, in the morning, he sees what the web's phone layout shows: a line under the title that
says where the draft stands (`Preparing…`, `3 suggestions · Apply all · Dismiss`, `Couldn’t draft · Retry`,
`Offline`), each open suggestion as a row in the page where it would land, and `N more open` at the end of the
planning part. He applies or skips one, or all. A suggestion that the web would show, the app shows, in the same
place and order; one the web would hide, the app hides.

Non-goals: rewording a suggestion before applying it (the web lets him type in a line or new to-do suggestion;
here he applies it and edits the row, which is then an ordinary line of the page); moving a to-do to another
day from the draft, and the events rows (1d.3); a quiet state for an account with no model (the web says
`Couldn’t draft · Retry` for it, and so does the app); the draft on any day but today; making the draft
without the server.

Anti-goals: a suggestion that becomes part of the page's document, is saved, copied or typed into before he
applies it; a row that moves under the line he is typing in; the draft's arrival costing a keystroke; a model
call the web would not have made (a second ask for a draft that stands); the draft's arrival taking away an
`Undo` he is being offered.

### 13.2 The route

`POST /api/v1/day-draft`, a thin wrapper of the server function the web already calls (`prepareDayDraft`), with
the same reading of the account as the other v1 routes.

- Request: `{ "date": "YYYY-MM-DD", "operationId": "<1 to 200 characters>" }`. The operation id is only logged.
- Reply `200`: `{ "setDraft": <string or null>, "owner": <string>, "modelOn": <boolean>, "remakeFailed":
  <boolean> }`. `setDraft` is the `set-draft` command as JSON text, exactly as the web's client receives it.
  The server stores nothing: the app sends that command itself, through `/api/v1/commands`.
- Errors are the v1 routes' own: `401` signed out, `415` not JSON, `400` a body that does not read. A date with
  no live day page answers `404 { "error": "not-found" }`, which is new: no v1 route has a 404 body today, and
  the function throws a plain error there that a v1 handler would turn into a 500 (which the app reads as "the
  server failed, try later"). So the decision table of `prepareDayDraft` moves into a plain server function
  (workspace, account and model in; reply out) that both the web's server function and this route call. An
  unexpected throw stays a 500.
- It is a change under `src/` and is its own pull request, merged first, as 1d.1's web change was. The same
  pull request moves the two wordings the app must share out of React files into plain functions the fixture
  script can run (`skippedLabel`, and the draft line's words), and adds the shared cases of §13.7.

### 13.3 When the app asks, and what it does with the answer

The rules are the web's (`use-day-draft.ts`), with the app's today in place of the device's date.

- **It asks** when today's page is on screen, the app is online and signed in, today's page exists, and no
  draft stands for it. A draft stands when it is stored (its JSON reads) and is not stale; it is stale when it
  is settled (marked ready, or any item decided) and its recipe is older than the current one. So a stored
  draft marked failed stands (reopening the app does not pay for another try; `Retry` does), and so does an
  unsettled one of any recipe.
- **At most twice** by itself for each day page in a run of the app: once when the page is first shown, and, if
  that ask failed or got no answer in 60 seconds, once more the next time he comes back to today's page (the app
  returning to the foreground, or today shown again). `Retry` always asks. A stale draft's suggestions stay on
  screen while it is asked for again.
- **The recipe** is a number the web raises when the draft's making changes (5 today). The app carries the same
  number, and a shared case holds the web's, so a raise on the web fails the app's tests until the app follows.
- **The answer.** A reply whose `owner` is not the workspace's owner is dropped. `remakeFailed` counts as a
  failed ask. `setDraft` null means the server's draft already stands: nothing to send, and the app loads the
  workspace so that a draft another device made shows now. Otherwise the app sends the command as its own write,
  waited for and not kept in the outbox, with no notice; if the send fails it is tried once more. A refusal
  `This day already has its draft` is success (another device's draft won). Any other refusal, a `400` among
  them (the command has limits of 50 items, 200 `moreOpen` and 500 allowed to-dos that the server's maker does
  not keep to), is a failed ask.
- **`set-draft` takes the server's one Undo**, like any command. So the app holds it back while an action is
  out, and while a notice offers an `Undo` that the server's slot holds (after an apply, an add, a row's or the
  strip's action). It sends as soon as that `Undo` is withdrawn or the notice is dismissed or times out. A
  `Skipped` notice does not hold it: its `Undo` does not use the slot. (The web sends at once and the `Undo` he
  is looking at then fails.) With VoiceOver on, a notice with a button does not time out; the draft then waits
  for him to dismiss it, which is the right order for someone still deciding.
- **Where it lives.** The model owns the ask (so "once for a page in a run" survives a screen being rebuilt) and
  learns of the app returning to the foreground; the screen tells it whether the Undo slot is being held.
- **The page never waits.** Typing, ticking and every row action go on while the draft is asked for. Nothing
  about the ask is stored on the device; an ask in flight when the app is closed is simply asked again.

### 13.4 The draft's line

One line directly under the day's title and status line, above the events line (the web's order), only on
today. It is the first row of the strip of 1d.1 (the same SwiftUI view, the same rules for the typed line when
its height changes).

| State | When | Shows |
|---|---|---|
| nothing | no draft stored and no ask in flight; or a ready draft with no open suggestion | no line |
| preparing | an ask is in flight and no suggestion is shown | the system's small progress view, `Preparing…` |
| held (1d.2b) | suggestions arrived while he was typing (§13.6) | `Suggestions ready`, button `Show` |
| open | at least one suggestion is shown | `1 suggestion` / `N suggestions`, buttons `Apply all` and `Dismiss` |
| failed | an ask in this run failed or got no answer in 60 seconds and nothing is stored; or the stored draft is marked failed and he has decided none of its items | `Couldn’t draft`, button `Retry` (after the open state's words when there are suggestions too) |
| offline | offline and no draft stored | `Offline` |

- The words are secondary text at the strip's size; the buttons are plain system buttons, `Apply all` and `Show`
  in the accent colour (they are the line's one primary action), `Dismiss` and `Retry` quiet. Each is at least
  44 points tall. At the accessibility sizes the buttons go under the words.
- `N` counts the suggestions shown in the page, not the stored items.
- While a second ask runs after a failed one, the line says `Preparing…` again.
- `Couldn’t draft` is secondary text like the rest (the web colours it as a warning): recorded.
- VoiceOver reads the line as its words; each button is its own element.

### 13.5 The suggestions in the page

A suggestion is a row of the page's list that is not a line of the page: it has no place in the document, the
caret never enters it, it is not selected, copied, saved, dragged or counted as a line. It sits where applying
it would put its row.

- **Which and where** is the web's `draftView`, read again against the page and the to-dos as they are each
  time the engine's state changes or a page is merged (never for a keystroke: a suggestion's place may lag his
  typing by one save): an open item whose to-do is done, cancelled, set aside, planned for a later day or
  already a row on the page is not shown; a line decided in another day's draft, or taken over by a later one,
  is not shown; one with no safe place is not shown. An item goes after its anchor's whole block (the line and
  what is nested under it). One with no anchor, a gone anchor or an anchor outside the planning part goes right
  after the planning heading and the run of to-do rows directly under it, and is not shown if that falls outside
  the planning part. Several on one anchor keep the draft's order.
- **A suggestion that fills an empty row** of the right kind: in 1d.2a it is drawn after that row. In 1d.2b it
  is drawn in the row's place and the empty row is not shown while it is, unless that row holds the caret: the
  row he is in is never taken out of the list, and the suggestion is drawn after it until the caret leaves.
- **What one shows.** Three kinds, by what it would become: a to-do (the system's dashed circle where a row has
  its circle; the web's is a dashed box, as its rows have boxes), a bullet (a dashed dot), a plain line (the
  web underlines it with dashes; here secondary ink alone, unless the spike's screenshots show it cannot be told
  from his own lines). The words in secondary colour: a carried to-do's current title, a new to-do's or line's
  own words. In the marks' place under the words, the age: the short date of the day the to-do was made
  (`Thu 11/19`), or of the day a carried line was written. A carried to-do he skipped on earlier days shows
  `skipped Sat, Sun` there instead (the web's wording, up to three days, then `skipped 5 times`); its `Another
  day` control comes with 1d.3.
- **Its two controls**, at the row's trailing end, always visible, each a 44-point plain button with a system
  symbol: `checkmark` (label `Apply <words>`) and `xmark` (label `Skip <words>`). There is no swipe and no menu
  on a suggestion, and the buttons are always visible, also with a pointer (the web hides them until hover
  there): recorded. VoiceOver reads the row as `Suggestion, <words>, <age or skipped days>` (the skipped days in
  their full form, `skipped Sat 11/21, Sun 11/22`) with `Apply` and `Skip` as its actions.
- **How it is told from his own rows**: secondary ink and the dashed circle (or, for a bullet or line, a dashed
  leading mark), nothing else; no box drawn around the row, no background. (The web's intent: "his row layout
  in muted ink, a dashed box, dot or underline as the only not-yours-yet mark".)
- **The list.** The editor gains rows of this kind as a general thing ("guest rows"). The host hands it the
  page and its guest rows in one call, so that a suggestion can leave in the same update that brings the real
  row. Each guest row has an id, the line it follows (or none: the start of the page) or replaces, a kind,
  words, a second line of small text, and actions, each a button or a menu, with an optional tap on the row
  itself (1d.2 uses two buttons; 1d.3 a menu and a tap); the host is told which was used. The editor knows
  nothing of drafts. Its list's items become "a line of the page, or a guest", so no guest can be mistaken for a
  line: today an id the editor does not know is drawn as a separator, a keystroke compares the page's lines with
  the list's items (with a guest present every keystroke would rebuild the list), the row that can be dimmed
  and the tap under the last line both assume lines only.
- **The spike**, before the plan is fixed, as the swipe was in 1c. It answers: whether items added or removed
  above the cell that holds the keyboard, in an animated update, keep the keyboard, and whether the list's
  offset can be corrected with no visible jump; whether marked text survives an update that adds items
  elsewhere; what VoiceOver's order and actions are on a row with no text view; and what the change of the
  list's items costs on the typing path with guests present.
- **`N more open`** (1d.2b) sits after the last block of the planning part (before a divider that closes it;
  with no headings, after the last top-level block that holds a to-do row), when the draft lists to-dos that are
  still offered and not on the page. A guest row with the system's disclosure chevron, folded when the page
  opens (the fold is the screen's, forgotten when he leaves today, as `Not today`'s is); open, one guest row for
  each to-do: dashed circle, title, age, and one `plus` button (label `Add <title> to today`). It shows for a
  failed draft too, and not while preparing or held.

### 13.6 Suggestions arriving while he types

Rows appearing above the line he is typing in must not move it, and must not appear under his thumbs.

- Whenever guest rows are added, removed or change while a line holds the keyboard, the list keeps that line
  where it is on screen, as it does when the strip's height changes (§12.3). A composition in progress is not
  disturbed: the cell being typed in is not reconfigured. (1d.2a; the list has this today only for the header.)
- (1d.2b) When suggestions become ready while the page is on screen and a key was pressed in the last 3
  seconds, they are held: the line says `Suggestions ready` with `Show`, and no suggestion row or `N more open`
  is drawn. They are released by `Show` or by 3 seconds without a key. A page opened with its draft already
  stored shows them at once. (The web's rule and timing.)

### 13.7 The readings in the Core

Pure, Foundation only, each checked against cases generated from the web's own functions:

- The draft's document as a value (`status`, `items` with every field of §1.2 of the survey, `moreOpen`,
  `recipe`), extending the small reader slice 1c made for `Since`. A draft whose JSON does not read is no draft
  (the web's `draftOf`); beyond that the web checks no shape and has no case to match, so a field of the wrong
  kind reads as absent. (The fixture script's hand-made draft with `moreOpen: false` is corrected in the web
  pull request.)
- `draftSettled`, `draftStale`, the planning part of a page (`planningRange`, its end, where `N more open`
  goes), what is offered (`eligibleTask`, `offeredOn`, `plannedAfter`), where an item sits (`placeItem`,
  `amongApplied`), what another day's draft decided or took over (`decidedElsewhere`, `takenOver`,
  `sameWords`, which lowercases as JavaScript's `toLocaleLowerCase` and reads white space as JavaScript's
  `\s`), the days a to-do was skipped (`skippedDays`) and their words (`skippedLabel`), and `draftView`
  over them: the suggestions to show with their places, and the `N more open` list.
- The draft line's state and words from the view, the ask's state and whether he is offline.
- The commands: `apply-draft`, `skip-draft`, `reopen-draft` (and `set-draft` as text passed through unread).
- Shared cases under `fixtures/core/draft/`: worlds built with the web's commands, covering at least every
  test name of `tests/day-draft.test.ts` and `tests/draft-apply-order.test.ts` that is about what is shown and
  where, the "not twice" cases across days, skipped-day counting, a draft that does not parse, and the recipe.

### 13.8 What a tap does

All are sent and waited for, like a row's actions (§11): one action at a time for the whole screen, they need
a connection, nothing is drawn ahead. While one is out its row is dimmed and every suggestion's buttons, the
line's buttons, the strip's controls and the rows' swipes are held.

| Tap | Command | Notice |
|---|---|---|
| `checkmark` on a suggestion | `apply-draft` with that item | `Applied`, `Undo` (8 s) |
| `Apply all` | `apply-draft` with every suggestion shown | `Applied` / `Applied N` (the server's count), `Undo` |
| `xmark` on a suggestion | `skip-draft` with that item | `Skipped`, `Undo` (10 s) |
| `Dismiss` | `skip-draft` with every suggestion shown | `Skipped` / `Skipped N`, `Undo` |
| `plus` in `N more open` | `plan-task` for the page's day | `Added`, `Undo` |
| `Retry` | asks again (§13.3) | none |
| `Show` | releases the held suggestions | none |

- **Undo** of an apply or an add is the server's `undo` of that operation, offered while the server's Undo slot
  still holds it (§11). Undo of a skip is `reopen-draft` naming the skip's operation and, for every skipped
  to-do, the day it was planned for when the skip was answered (none, written as JSON `null`, when it was not
  planned); it does not depend on the Undo slot, so its button is not withdrawn when the slot changes. After
  it the notice says `Undone`.
- **A partial Apply all.** The server applies what it can and leaves the rest open; the notice says its count
  (`Applied 2`), and what was left stays a suggestion if it is still shown. (The web also writes `Not applied ·
  changed elsewhere` where each dropped one was: left out.)
- **Refusals** read as the web's notes: `Not applied · changed elsewhere` (the server's `Nothing to apply`),
  `Not skipped · changed elsewhere` (`Nothing to skip`), and for a refused undo or reopen the web's own `Can't
  undo · edited since` here (a row's refused undo keeps slice 1c's `Can't undo · changed since`); offline and
  the other failures as §11's. The refusal's reason has to reach the screen, which today learns only "not done".
- **The `Skipped` notice stays 10 seconds** (the web's time for it; the other notices keep theirs).
- After an apply the row is an ordinary line of the page, with the marks of 1c (`Since Nov 19` when it has been
  carried seven days or more). The suggestion row leaves in the same list update that brings the real row, so
  nothing jumps.
- The `Skipped` notice has no `Move to` yet (1d.3).

### 13.9 Moving from the draft, and the events rows (1d.3): the outline, designed in §14

- `Move to` in the `Skipped` notice when a skipped item is a to-do: a second control in the notice that opens
  the system menu of days (`Mon 11/30`, `Pick date…`), sending `snooze-draft`; its notice `Moved to Mon, Nov
  30` with `Undo` (the server's `undo`), which brings the `Skipped` notice back.
- `Another day` on a suggestion with skipped days: the same menu, sending `move-draft`; `Moved to …`, `Undo`.
- The rows under the `Events` heading for events whose chip is on another page: guest rows with the time, the
  title and where the line is (`in Notes`, a page's title), tapped to go there.

### 13.10 Checks, and what is left out

- Every shared case passes in the Core; the parity table lists each web behaviour of the survey's sections 1
  to 3 as done, left out with its reason, or 1d.3.
- UI tests on a seeded server whose draft is made by a hand-written `set-draft` (no model): the line's states,
  suggestions in their places, apply, skip, apply all, dismiss, undo of each, `N more open`, held while typing,
  and the typed line's place through every one of them. A failed draft (the seeded server has no model) shows
  `Couldn’t draft · Retry` with `N more open`. `Preparing…` is seen in the app's unit tests with a held answer:
  a server with no model answers at once.
- The typing budget holds with a draft's suggestions on the page.
- Left out, recorded: rewording a suggestion before applying; a quiet no-model state; the web's decided looks
  drawn ahead (the app waits for the server); the 1-second struck-through hold of a skipped suggestion; the
  web's focus hand-over between suggestions' buttons; the per-row note after a partial Apply all; the warning
  colour of `Couldn’t draft`; the two buttons hidden until hover with a pointer; the darker ink of the opened
  `N more open` rows.

## 14. Slice 1d.3: moving from the draft, and the events rows

Written 2026-11-29 against the web as it is (`day-draft.tsx`'s `showSkipped`, `moveTo`, `Band`, `DayChoices`,
`moveDays`, `showMoved`; `use-day-draft.ts`'s `snooze`, `undoMove`, `move`; `workspace.ts`'s `snooze-draft` and
`move-draft`; `event-rows.tsx`, `line-ref-chip.tsx`, `line-jump.ts`, `page-refs.ts`'s `resolveLine`;
`tests/draft-snooze.test.ts`, `tests/draft-skipped-days.test.ts`) and the app after 1d.2b
(`docs/plan/native-phase-1d2b.md`: its Corrections and its Decisions made while building bind here). §13.9 is the
outline this replaces. Two things the outline did not know:

- **The web has no menu of days for either.** The `Skipped` notice draws a second row under its words, `Move to  Sat
  11/28  Mon 11/30  Pick…`, as small buttons; a suggestion's `Another day ▸` opens the same row of buttons under the
  band. The app's notice is one line of words and its buttons (§11.5), and a list row has no room for a row of day
  buttons that comes and goes; so the app puts the same days in the system's menu (`UIMenu` from a button), as the
  outline said. The days, their words and what each sends are the web's.
- **An events row is not only for a chip on another page.** The web leaves out only the events whose chip sits under
  this same page's `Events` heading (that line already is the row); a chip elsewhere on this page has a row too, its
  place worded `in Notes` or `on this page`. And with no `Events` heading the rows still show, after the carried
  to-dos and brought lines, under a quiet `Events` label.

### 14.1 Goals, non-goals, anti-goals

**Goals.** On today's page, what the web's phone layout offers after a skip and on a suggestion skipped before: he
moves a skipped to-do to a later day from the `Skipped` notice (`Move to`), or a carried suggestion he skipped on
earlier days straight to a later day (`Another day`), each with the web's words and an `Undo`. On any day's page, the
day's events are rows of the page's list under its `Events` heading, each with its time, its title and where its line
is; a tap goes to that line. And, first, the day screen gives up two pieces it has grown (the hold of suggestions, the
composing of the page's guest rows), and every guest row tapped whole answers a press.

**Non-goals** (each in §14.11 with its reason): opening an event written on a page that is not a day page (the app
has no document page); making, editing or moving a `@date` chip (1f); the web's screen for a later day without a
page, and its events list; the reminders line under the rows (`RemindersStopped`); moving a line suggestion to a day
(a line has no day, on the web too); moving from the draft offline; drawing a move ahead.

**Anti-goals** (the standing ones bind): nothing new on the keystroke path (a menu's days, an events row's words and
its place are worked out when a state is drawn, never on a key); the editor knows nothing of drafts or events (a guest
is a row with words, a mark, buttons, a menu and a tap, and reports which was used); nothing predicted is stored; the
server stays the authority (nothing is drawn ahead; a move's notice is worded from the state that holds its answer);
one action out at a time for the whole screen. And for this slice: a menu that offers a day the server will refuse; an
`Undo` the server will refuse for a reason the app knows; a row that moves under the line he is typing in; a tap on
an events row that loses words he typed.

### 14.2 First: the two pieces the day screen gives up (behaviour unchanged)

`DayViewController.swift` is about 1,840 lines. Before anything of 1d.3 is added, two values are taken out of it, each
in a file of its own in `DaythreadUI`, internal, with no UIKit (Foundation, the Core and the editor's `GuestRow`
value), each with tests of its own that hold every rule the screen's tests hold today. The screen's tests pass
unchanged; the members they read (`suggestionsHeld`, `drawnSuggestions`, `moreOpenIsOpen`) stay on the screen as
properties that read the values. A builder moves the code as it is first, in its own commit with the tests unchanged,
and only then writes the values' own tests.

**`SuggestionHold`** (§13.6 and 1d.2b's Corrections, as built), a struct. It owns: when he last typed; the visit the
hold belongs to (today and the account it was drawn under); whether suggestions were let through on this visit
(`revealed`); whether they are held; whether `N more open` was on screen when the hold began (it then stays); and
whether a release is due at the next draw. What it decides:

- `typed(at:)`: the one thing a keystroke does.
- `draw(ready:placesSuggestions:moreOpenOnScreen:visit:now:)`, the one place the hold is decided, when a state is
  drawn: it answers what may be handed (everything; nothing; `N more open` alone), with every rule of today's
  `letThrough` (forgotten when nothing is ready; a page he came to with its draft stored shows at once; held when
  suggestions arrive after a draw with none on the same visit within 3 seconds of typing; a hold run out or due ends
  here).
- `left(now:)`: the seconds still to wait (a clock gone back counts his last key as now).
- `release(listCanDrawNow:)`: `Show` or the wait ran out; answers whether to draw now, else marks the release due.
- `cameBack(now:)`: back from the background, a hold whose time ran out is released.
- `forget()`, and `visitEnded(day:owner:)` for the check `showDay` makes today (he left today, today moved on, the
  account changed).

What stays in the screen: the wait itself (the task that sleeps with the injected `holdSleep` and calls back), and
calling `showDay` when the hold answers that a draw is due.

**`DayGuests`**, a struct: the composer of the page's guest rows. It owns: the guest ids and their prefixes (the
suggestions' item ids, `more-open`, `more-open:<taskId>`, and 1d.3's `event:<eventId>` and `events-label`); `Handed`
(the guests handed and, of them, the suggestions' ids, which the line counts and `Apply all` and `Dismiss` name) and
`withheld` (what the line counts while held); the placing on a page's words, kept for the words it was placed on
(today's `draftGuests`); the fold of `N more open` (open or folded, the to-dos and the place it was drawn with;
forgotten when its list empties or he leaves today); every `GuestRow` value the page shows (a suggestion with its
buttons and, from 1d.3, its `Another day` menu; the fold and its rows; 1d.3's events rows); and reading a guest's
reported action back as what it means (apply, skip, move to a day, pick a day, toggle the fold, add, open an event).
It is handed the draft's view, the line's state, the day's events rows (§14.7), the page's words and the hold's
answer, and gives the `Handed` to give the list.

What stays in the screen: reading `draftView` (`readDraft`, `draftReads`), the draft's line (`showDraft`), handing to
the list (`handGuests`, `replaceList`, `keepsHandedGuests` while his draft is behind; the screen holds the last
`Handed` it gave, a value of `DayGuests`' type), and every action (what a tap sends, its notice, its Undo).
`DayViewController.holdAfterTyping` stays where the tests read it. So the screen keeps the questions only it can
answer (what is drawn now, what is out), and the two values answer the rest.

**The order of a draw** is place, then decide, then compose: `DayGuests` places the suggestions and `N more open` on
the page's words and says whether any suggestion could be drawn; `SuggestionHold.draw` decides from that and answers
what may be handed, and whether a hold began (the screen then starts the wait); `DayGuests` then composes the `Handed`
and `withheld` from that answer.

**Where their tests live**: in the hosted tests (`native/Tests`), as the screen's do: the UI package has no test
target of its own and does not build on macOS.

### 14.3 A guest row tapped whole answers a press

Today a guest's tap is a tap recognizer on the cell, and nothing shows while it is pressed (1d.2b's Decisions: the fold
`N more open` feels inert for the instant before its chevron turns). 1d.3 adds rows that are only tapped (the events
rows). So: **every guest row with a tap, and only such a row, takes the system's own list highlight while it is
pressed**, as a row of Settings does.

- The list lets the collection view highlight and select an item (`allowsSelection` true, today false), and says yes
  to a highlight only for a guest that has a tap while actions are not held; never for a line of the page, a guest
  with only buttons (a suggestion, a row under `N more open`) or a held one. A selection is reported as the guest's tap
  and taken away at once, animated, so nothing stays selected. The cell's background is the list's own
  (`UIBackgroundConfiguration.listPlainCell()`), so the highlight is the system's colour and timing, light and dark.
  The tap recognizer goes. VoiceOver's activation stays the cell's `accessibilityActivate`.
- A guest's buttons keep their own pressed look (the symbol dims, as now) and their touches: a touch on a button is the
  button's, not the row's.
- **Checked first**, as the first task of 1d.3a, on the simulator: that selection allowed on the list changes nothing
  for the lines (a tap in a line's words puts the caret where it lands; the tap under the last line still works; a
  touch and hold on a line's words is still the text's; a to-do row's swipe still opens). If any of that changes, the
  fallback is the cell's own: the guest cell tracks its touch (began, moved out, ended, cancelled) and draws the list's
  background configuration for the highlighted state itself, the same colour. Which one was built is recorded with
  what was seen.

### 14.4 The menu of days

One reading in the Core gives the days for both places, the web's (`moveDays` in `day-draft.tsx`; the notice works
out the same list inline):

- **The days**: the web's `anotherDayOptions` for today (`Tomorrow`, `This weekend` Monday to Thursday, `Next week`,
  never two for one date), less tomorrow (a skip already means "not today": the draft offers it again tomorrow), and
  only days after the draft's own day. On today's page (the only page with a draft) that is: Monday to Thursday, the
  Saturday and the next Monday; Friday and Saturday, the next Monday; Sunday, none.
- **Their words**: the web's short label, `Sat 11/28`, `Mon 11/30` (`shortLabel`), then `Pick date…`. (The web's
  notice and band say `Pick…`; the app's other menus of days say `Pick date…`, and so does the web's row menu: one word
  for one thing in the app.) The menu is titled as the web labels its row of buttons (§14.5, §14.6).
- **`Pick date…`** opens the system's calendar, the one a row's `Pick date…` opens (`UICalendarView`, a popover from
  the control on a wide screen, a sheet on the phone), nothing selected, the first day it allows the day after today
  (the web's `pickDate(addDays(day, 1))`; on a suggestion the day after the later of today and the draft's day, the
  web's `DayChoices`). Cancelling sends nothing. A day picked there is sent once the calendar's dismissal has
  completed, by a path that does not refuse because a controller is presented (today `decide` and `addOpen` return
  at once while one is, and a row's picker dismisses and acts in the same breath): the send starts in the
  dismissal's completion. `DayPickerViewController` gains a cancel callback (the calendar closed with nothing picked:
  its own cancel, or the popover or sheet dismissed by a tap or a swipe), which the notice's path uses (§14.5).
- **Today** is the app's today (the account's time zone), as everywhere in the app. A menu is made when its control is
  drawn: the notice's when the notice is shown, a suggestion's when the page's guests are composed (each state). The
  screen draws again at the account's midnight, so a suggestion's menu follows it, and the notice goes with the day
  (the screen dismisses its notice whenever the day it draws changes, §14.5). Whatever a menu or the calendar was
  opened from, **a choice is sent only if the app's today is still the day its menu was made for**, as a row action
  whose today changed is not sent (1d.2a); otherwise `Not done · your text is kept`.
- **The same control in both places**: a plain system button (`UIButton.Configuration.plain()`) with the system's
  pop-up indicator (`indicator = .popup`) and its menu as its primary action (`showsMenuAsPrimaryAction`), the menu a
  `UIMenu` of `UIAction`s. In the notice it is `Move to` at the notice's text size; on a suggestion `Another day` at the
  footnote's. One builder of the menu's items in the UI, from the Core's days.

### 14.5 `Move to` in the `Skipped` notice (`snooze-draft`)

**When it shows.** On the `Skipped` / `Skipped N` notice of an `xmark` or of `Dismiss`, when the skip's ticket holds at
least one to-do (`seen` is not empty: a skipped line has no day). Not on a notice of lines only. It leaves with
`Undo`, and the ticket is dropped, the moment any other action starts (every start withdraws the notice's `Undo` and
forgets what it was of, as the screen does today), so it is never there while another action is out. At the
account's midnight the whole notice goes with the day, as every notice does when the drawn day changes.

**What it shows.** The notice becomes its words and two controls, in this order on one line: the words (`Skipped`),
`Move to` (with the pop-up indicator), `Undo`. `Undo` keeps the trailing end it has in every notice. From the
accessibility text sizes the three go one under the other, each at the leading edge, each control at least 44 points
tall. Its menu:

- titled as the web labels the row (`showSkipped`): `Move to` when every skipped item is a to-do, `Move the to-do to`
  when one of several is, `Move 2 to-dos to` when some are;
- the days of §14.4, then `Pick date…`. With no day (on a Sunday) the menu holds `Pick date…` alone.

**How long it stays.** 10 seconds, as `Skipped` does now, and `NoticeView` is not paused for its menu or the
calendar: if its time runs out while the menu is open, the menu goes with it and nothing is chosen. A day picked in
the calendar is sent even when the notice has gone meanwhile (no other action can start while the calendar is up, so
the ticket still stands). When the calendar is cancelled, the screen shows the same notice again, the same words,
ticket, `Undo` and `Move to`, for 10 seconds. (The web instead sets the notice's time to none while its picker is open.)
With VoiceOver running it does not leave on a timer, as any notice with a button.

**VoiceOver.** The words are announced when the notice shows, as now. The elements, in order: the words, carrying the
custom actions `Undo`, then one per day with the web's accessible names, `Move to Sat, Nov 28` (or `Move the to-do to
Sat, Nov 28`, `Move 2 to-dos to Sat, Nov 28`), then `Move to another day` (the label, then `another day`), which opens
the calendar; the `Move to` button (the system reads a menu button as a pop-up button); the `Undo` button.

**A day chosen.** The `Skipped` notice leaves at once, its `Undo` with it (the web closes it too); the action is out
(its origin the notice: nothing on the page is dimmed, as the skipped rows are gone; the strip, the line, every guest's
controls and every row's actions are held, as for any action); and, once his words on today's page are handed over and
saved, as for every draft action (§13.8), the app sends:

```json
{ "type": "snooze-draft", "pageId": "<today's page>", "itemIds": ["<the ticket's items>"], "date": "2026-11-30",
  "today": "<the app's today>", "skippedBy": "<the skip's operation id>",
  "seen": { "<item id>": "2026-11-20", "<item id>": null } }
```

`itemIds`, `skippedBy` and `seen` are the ticket's, exactly as the skip's `Undo` sends them (`seen` in the draft's item
order, `null` for a to-do that was not planned); `readsBeyond: true`, on the copy's revision, never while today's page
has a draft.

**What the server does** (`workspace.ts`): each item of the ticket that is a to-do, still skipped by that skip, not
moved since and whose to-do is still planned as `seen` says, is planned on the date (`planOn` with `from` today, as a
row's move) and stays skipped here, now with `until` the date and `by` this operation; lines are left as they are. Its
receipt reads `Moved to 2026-11-30` or `Moved 2 to 2026-11-30`. It takes the server's one Undo slot.

**What the page shows.** Nothing on today's page moves: the skipped suggestions were already gone. The strip's facts
follow the state as always (a to-do due today and moved stays in `Due soon`, by the web's rule). The draft's line
counts what is shown, unchanged.

**The notice after it**, worded from the state that holds the answer, as the web words it (`moveTo`): `moved` is how
many of the ticket's items that state shows with `until` the date and `by` this operation; `left` is the ticket's
to-dos less `moved`.

| Moved | Notice |
|---|---|
| one | `Moved to Mon, Nov 30` |
| several | `Moved 2 to Mon, Nov 30` |
| fewer than the ticket's to-dos | then ` · 1 changed elsewhere` |

The date is the long form (`Mon, Nov 30`: the web's `noticeDate`, the app's `DayWords.longLabel`, no year). With
`Undo`, 8 seconds, under §11.5's rule (the server's slot), so it holds back a waiting `set-draft` as an apply's does.

**Its `Undo`** sends `{ "type": "undo", "targetOperationId": "<the move's operation id>" }`, waited for. Done: the
`Skipped` notice comes back with the same ticket and words, its own `Undo` (`reopen-draft`, which works again: the undo
put each item back to `by` the skip) and `Move to`, for its full 10 seconds, as the web shows it again
(`showSkipped(draft, ticket)`); no `Undone`. Refused: `Can't undo · edited since`. Failed: `Couldn't undo · your text is
kept`. Withdrawn under §11.5 (he types, the slot moves): the move stands, and the `Skipped` notice cannot come back.

**Refusals and failures**, each with no `Undo`; the `Skipped` notice is not brought back (the skip stands, as on the
web):

| Case | What happens |
|---|---|
| the server's `Pick a later day` | `Not moved · pick a later day` (the menu cannot offer such a day; kept for a race the app did not catch) |
| `Nothing to move`, `Changed elsewhere since; nothing moved`, `No draft for this day`, `Not a day page` | `Not moved · changed elsewhere` |
| offline, a failure, the account changed (`perform` answers `.signedOut`), today's page has a draft that cannot be saved | `Not done · your text is kept` (the web says nothing for a failure, its save bar does; the app's rule for every action) |
| the app's today changed since the menu was made (a calendar left open across midnight) | not sent; `Not done · your text is kept` |

The refusal's reason reaches the screen as 1d.2a's decisions' does.

### 14.6 `Another day` on a suggestion (`move-draft`)

**Which suggestions.** A carried to-do he skipped on earlier days: those whose small text is `skipped Sat, Sun`
(`skippedDays` not empty), the web's rule (`skips` in `Band`). Not a new to-do, a bullet or a line; none while
suggestions are held (none is drawn). On a Sunday it still shows, its menu holding `Pick date…` alone, as the web's
row then shows `Pick…` alone.

**What it shows.** In the small text's line, after the skipped days and ` · `: `skipped Sat, Sun · Another day`, with
`Another day` the menu button of §14.4 (footnote, the secondary colour, the pop-up indicator), as the web's phone band
puts `Another day ▸` at the end of its meta line; `checkmark` and `xmark` stay where they are. When the small text and
the button do not fit on one line, the button goes under the small text, never cut, as a tag goes under a row's words
(§12.3). Its touch target is at least 44 points tall without making the row taller. The menu is titled `Move to` (the
web's row of choices), with the days of §14.4 and `Pick date…`.

- **How the cell lays that out is not settled by reading.** The small text is today the list content configuration's
  `secondaryAttributedText`, which the system lays out and wraps, and has no place for a control. A throwaway spike
  decides it **before 1d.3b is planned**. It must show, at the default and the largest text sizes and in landscape: the
  button after the small text when both fit and under it when they do not, never cut; a 44-point touch target that
  does not make the row taller and does not take touches from the 44-point `checkmark` and `xmark` beside it; and the
  row still one VoiceOver element. Its first try: reserve the button's width inside the secondary text with an
  invisible attachment at its end, put the button on the cell over that place (as the words and buttons are put on the
  cell today), and clamp its hit area to the cell. Its report says what was built and what was seen, with screenshots.
  **If the small text has to leave `secondaryAttributedText`** (laid out by the cell itself, as the words are), that
  move is made in 1d.3a, behaviour unchanged, so 1d.3b only adds the button.
- **In the editor** this is a general thing: a guest's small text may end in one menu button, given as a title, an
  accessible label, and the menu's title and items (each an id and a title); the list reports `(guestID, itemID)` as it
  reports a button, and gives its host the button's frame to anchor the calendar (`sourceRect(ofGuest:)`). The menu
  does not open while actions are held (the button is disabled), and an item chosen for a guest no longer drawn is
  reported as nothing, as a button's tap is today.
- **VoiceOver**: the row stays one element, read as now (`Suggestion, Buy paint, skipped Sat 11/21, Sun 11/22`), with
  the custom actions `Apply`, `Skip`, then one per day, `Move to Sat, Nov 28` (the web's accessible name, `Move <title>
  to Sat, Nov 28`, less the title the row already reads), then `Move to another day`, which opens the calendar anchored
  on the row. The button's own label, for Voice Control and Full Keyboard Access, is `Another day`.

**A day chosen.** Sent as the suggestion's `checkmark` is (§13.8): the row dimmed while it is out, his words handed over
and saved first, then, if the suggestion is still shown in the draft as the screen draws it after the hand-over:

```json
{ "type": "move-draft", "pageId": "<today's page>", "itemId": "<the item>", "date": "2026-11-30", "today": "<the app's today>" }
```

The server (`workspace.ts`) plans the to-do on that day (`from` today) and marks the item skipped with `until` the date
and `via: "row"`, in one write, so one `Undo` takes back both. Receipt `Moved to 2026-11-30`; it takes the server's
Undo slot.

**What the page shows.** The suggestion leaves with the state that holds the answer (nothing drawn ahead: no `moved to
Sat 11/28` held for a second, as the web draws it), and the line's count drops by one. The notice: `Moved to Mon, Nov
30` (the long form), `Undo`, 8 seconds, §11.5's rule. Its `Undo` is the server's `undo` of the move: done, `Undone`, and
the suggestion comes back (held like any suggestion that returns within 3 seconds of a key, 1d.2b); refused `Can't undo
· edited since`; failed `Couldn't undo · your text is kept`.

**Refusals and failures.** None of the item still shown after the hand-over (the suggestion gone while the menu or the
calendar was open: decided elsewhere, applied, the draft remade): nothing is sent, `Not moved · changed elsewhere`, as
1d.2a says `Not applied · changed elsewhere` there. The server's refusals, offline, a failure, the account changed and
today changed: as §14.5's table.

### 14.7 The events rows

**Which events** (the web's `rowsFor`, exactly): on a day page the app draws (today, a past day, a later day with a
page; not a page in Trash, which the app does not draw), the day's events (`dayEvents`: the chips of every live page
that is not a template or a draft, one per event id, from the newest day page holding it, else the first in the
workspace's page order; the Core already reads them, §12.2), less those whose chip is in a line of **this page's own**
`Events` section: the lines under its top-level heading titled `Events` (trimmed, any case), nested lines included, to
the next heading of the same level or higher. Those lines already are the rows.

**Their order**: the day's (all-day first, then by the time's text; ties in the order each event was first met).

**Where.** Rows of the page's list, guests of the editor like suggestions (a row with words, a mark of its own, a small
line, a tap; the editor knows nothing of events). The web's `eventsAnchor`:

- With a top-level `Events` heading: right after that heading's whole block (the heading and anything nested in it),
  so the rows sit above his own lines of that section.
- With none: after the block just before the web's `broughtInsertIndex` (after the carried to-dos and the lines brought
  from other days, where a new row would go, never under a heading of his own), or before the page's first line when
  that is the start; and the rows are led by a label row, `Events`.
- On a line that the draft's guests follow too (a suggestion with no anchor and the rows both after the planning part's
  to-dos), the events rows come first, then the suggestions, then `N more open`: the order the web's two widgets take
  at one position (its events plugin is registered before the draft's). Confirmed on the web's phone layout in the web
  task, and recorded if it differs.
- Placed on the page's words when a state is drawn (never on a key), as suggestions are: when his typing takes the
  anchor away (he renames or removes the heading), the rows are drawn nowhere until the next state places them again.

**What a row shows** (the web's `EventRows` on the phone):

- **The time**, in a column of its own where his rows' words start (the web indents the rows by its rows' text
  column), as wide as the widest time at the text size (`12:00 PM`, tabular figures), in the secondary colour: the
  web's `rowTime`, `10:30 AM`, `3:00 PM` (always with the minutes, unlike the strip's `3 PM`). No time: `All day`, in
  the tertiary colour.
- **The title**, body text after the time column, wrapping: in the label colour; `Untitled event` in the tertiary
  colour when it has no words; in the secondary colour when its chip is on this same page (the web's `is-here`).
- **Where the line is**, the small line under the title (the app puts what the web sets at a line's end on a line
  under the words, §11.2; the web lets it wrap under the title on a narrow phone anyway): the `arrow.up.right` symbol
  (the web's line-link mark), then the web's `backLabel`:
  - a chip on another day page: that day, long form, then ` · ` and the section when the line is under a heading:
    `Thu, Oct 22 · Notes`, or `Thu, Oct 22`;
  - a chip on a page that is not a day page: its title (`Trip notes`; `Untitled` for none), never a section;
  - a chip on this page: `in Notes` (its section), or `on this page` under no heading.
  The section is the nearest top-level heading above the line, its words trimmed; none when it has none.
- **What is read, and when**: composing the rows parses no page. The index's walk of the pages, which already collects
  each chip (`EventCollector`), records two more things of each holder: the `taskId` of the to-do row holding the chip
  (none for another line), and the section title above the line. Swift's `DayEvent` gains `taskId`, as the web's has
  (`chip-events.ts`, `types.ts`). `EventRows.of` reads only the index and the page shown.
- **The label row** (no `Events` heading): `Events`, footnote, the secondary colour (the web's `event-rows-label`);
  VoiceOver reads it as a header. No tap.
- **VoiceOver**: one element per row, `10:30 AM, Standup with Lu, Thu, Oct 22 · Notes`, a button when it has a tap, no
  word before it (the web gives the rows none).
- In the editor these are two more guest kinds, kept general: a row with a leading text column (`timed`: its text, and
  whether it is quiet), and a label row; a guest's words and small text gain an ink (the label colour, secondary,
  tertiary), and the small text an optional leading symbol. A suggestion's look does not change.

**Where a tap goes** (the web's `LineRefChip`): to the line where it is now, as the web's `resolveLine` says
(`LineTarget.resolve` in the Core):

- a chip in a to-do's row follows its to-do. Its rows are taken in the web's order (`rowsOf`): day pages newest first,
  then pages that are not day pages in their stored order, and on one page in document order; live pages only (what
  the web's `find` of a row not in Trash leaves). An open to-do goes to its row on the day it is planned for, a done
  one to its row on the day it was done (else the day it was planned for), and otherwise to the first of those rows.
  `TodoIndex.rows(of:)` holds a to-do's rows in the workspace's page order, so the resolve sorts them so; it does not
  take that order as the web's.
- any other line is on its own page (or, moved by cut and paste, wherever a live page holds its id).

**When it is resolved.** Every row is resolved when it is composed, from the index, and **has a tap only when its
target is a live day page**. A row whose target is not a day page (the app has no such screen) shows its place, takes
no press and has no button trait, as the events line is words when there is nowhere to go (§12.4). At the tap it is
resolved again, on the workspace drawn then; if the target is then no live day page, or that page holds no such line,
the page stays where it is and the notice says `Couldn't find that line` for 4 seconds, with no button (the web's
words and time).

**What a tap does:**

- **On the day shown**: what he is composing is committed, the keyboard goes down (the web leaves nothing focused after
  a jump), the list scrolls so the row is a third of the way down what the list shows (the web's `jumpToBlock`), and the
  row is tinted for 1.5 seconds: its background the accent colour at low opacity, fading out (with Reduce Motion,
  shown for 1.5 seconds and gone, no fade). The caret goes nowhere.
- **On another day's page**: the screen shows that day in place, as the day picker does (no Back; the Today tab
  returns), keeping the jump as pending. The jump runs inside the `showDay` that draws that day, after it has handed the
  page to the list and set the offset back to the top for the new day (and after it dismissed the notice of the day
  before), so neither undoes it: the row is scrolled to and tinted as above, or, if the page as drawn has no such row
  (it changed meanwhile), the page stays at its top and the notice says `Couldn't find that line`. If that day has no
  live page by then, its empty state shows and nothing more happens. The jump waits for that one draw only: leaving
  the day first forgets it.
- A tap while an action is out does nothing (a guest's tap is held, as the fold's is). A tap while a merge is being
  handed over is answered on the page drawn after it.

**While suggestions are held** (1d.2b) the events rows are drawn: the hold is the draft's (the web holds only its
bands). **While he types next to them**: they are guests, so when they come, go or change while a line holds the
keyboard that line stays where it is on the screen and a composition is not touched (§13.6); they change only when a
state is drawn, never on a key.

**The strip's events line** (§12.4) now goes to the rows: a tap scrolls to the first events guest (the label row or
the first row) a third of the way down and tints it, as the web's `TodayEvents` jumps to its rows, else to the
`Events` heading as now. Today with events always has one or the other, so the line is a button whenever today's page
is drawn (still words above "No page for …" and above a page in Trash).

### 14.8 What is built

- **Web (its own pull request, merged first)**: nothing it shows changes. Out of React files into `.ts` files beside
  them, which the components then call: `rowsFor`, `eventsAnchor`, `rowTime`, `backLabel` and `sectionTitleOf` (into
  `event-words.ts`); the Move to words (`moveLabel`: `Move to` / `Move the to-do to` / `Move N to-dos to`), the moved
  notice (`movedNotice(moved, date, left)`), `Not moved · pick a later day`, `Not moved · changed elsewhere`, the
  accessible names, and `moveDays` with the notice's list and the pickers' first day (into `draft-words.ts`).
  `scripts/export-core-fixtures.ts` gains the cases of §14.10.
- **Core**: the move days and the pickers' first day; the words of §14.9;
  `Command.snoozeDraft(ticket:pageId:date:today:)` and `Command.moveDraft(pageId:itemId:date:today:)`, written as the
  web writes them; the moved notice read from the state that holds the answer (`until`, `by`); the events rows of a day
  page (`EventRows.of(page:in:index:)`: each row's words, ink and target resolved at composing, and the anchor with
  whether it is labelled), from the index alone, parsing no page; `EventCollector` records each holder's `taskId` and
  section title in the walk it already makes, and `DayEvent` gains `taskId`; the web's `broughtInsertIndex` (with
  `dayRowInsertIndex` under it); `LineTarget.resolve`, the web's `resolveLine`, over the index's rows of a to-do sorted
  in the web's order (§14.7) and the live pages.
- **Editor**: the press of §14.3. For the jump, exactly (today `scroll(toRow:)`, `sourceRect(ofRow:)` and the cell
  lookup find lines only, and `scroll(toRow:)` puts the row at the top, which seven tests rely on):
  - a position parameter on the scroll, `scroll(toRow:animated:position:)`, whose default is the top, so every
    existing caller and test is unchanged; the other position is a third of the way down what the list shows;
  - a scroll that reaches a guest by its id (the label row or an events row, for the strip's events line);
  - a tint of a row, a line or a guest, by id (the accent colour at low opacity for 1.5 seconds, fading out unless
    Reduce Motion is on), which a later reconfigure of the cell does not cut short.
  Then the `timed` and label guest kinds, the ink and the small text's symbol (1d.3a); and in 1d.3b the menu button at
  the end of a guest's small text, its reports and `sourceRect(ofGuest:)`, built as the spike of §14.6 found.
- **UI**: `SuggestionHold` and `DayGuests` (§14.2), first; the notice's second control (`Notice` gains its choices: a
  button title, a menu title, items with their accessible names; `NoticeView` lays it out and reports the choice, with
  no pause of its own); `DayPickerViewController`'s cancel callback, and the send from the calendar after its dismissal
  has completed (§14.4); `Move to` and `Another day` sent, worded and undone (`AppModel` gains `snooze` and `move`
  beside `decide`, with the hand-over, the today check and the refusal's reason); the `Skipped` notice shown again after
  a cancelled calendar and brought back by the move's `Undo`; `ActionOrigin` gains the notice; the events rows composed
  by `DayGuests`; the tap's target, the jump, and the pending jump run inside the `showDay` that draws its day; the
  events line pointing at the rows.

### 14.9 Every string the slice shows

The middle dot is U+00B7 and the ellipsis U+2026 everywhere.

| Words | Where | Source |
|---|---|---|
| `Move to` | the `Skipped` notice's second control; its menu's title when every skipped item is a to-do; a suggestion's menu's title | `day-draft.tsx` (`showSkipped`'s label, `DayChoices`' label) |
| `Move the to-do to`, `Move 2 to-dos to` | the title of the notice's menu after a mixed skip | `showSkipped` |
| `Sat 11/28`, `Mon 11/30` | the days of both menus | `shortLabel`, `moveDays` |
| `Pick date…` | the last item of both menus | the app's menus of days (1c, 1d.1) and the web's row menu; the web's notice and band say `Pick…` |
| `Move to Sat, Nov 28`, `Move the to-do to Sat, Nov 28`, `Move 2 to-dos to Sat, Nov 28`, `Move to another day` | VoiceOver custom actions of the notice | the web's `aria-label`s in `showSkipped` |
| `Move to Sat, Nov 28`, `Move to another day` | VoiceOver custom actions of a suggestion | the web's `aria-label`s in `DayChoices`, less the title |
| `Another day` | the menu button in a skipped suggestion's small text, and its label | `Band` |
| `Moved to Mon, Nov 30`, `Moved 2 to Mon, Nov 30`, then ` · 1 changed elsewhere` | the notice after `Move to`, with `Undo`, 8 s | `moveTo` |
| `Moved to Mon, Nov 30` | the notice after a suggestion's `Another day`, with `Undo`, 8 s | `showMoved` |
| `Not moved · pick a later day`, `Not moved · changed elsewhere` | refusals, 6 s | `moveTo`, `moveAndTell` |
| `Skipped`, `Skipped N`, `Undone`, `Can't undo · edited since`, `Couldn't undo · your text is kept`, `Not done · your text is kept` | as in 1d.2a | 1d.2a |
| `Events` | the label row when the page has no `Events` heading | `EventRows` (`event-rows-label`) |
| `10:30 AM`, `3:00 PM`, `All day` | an events row's time | `rowTime` |
| `Untitled event` | an events row with no title | `EventRows` |
| `Thu, Oct 22 · Notes`, `Thu, Oct 22`, `Trip notes`, `Untitled`, `in Notes`, `on this page`, after the `arrow.up.right` symbol | an events row's place | `backLabel`, `displayPageTitle` |
| `Couldn't find that line` | the notice when the line is not on the page opened, 4 s, no button | `line-ref-chip.tsx` |

`docs/design/native-system.md` gets these, the notice's second control, the guest's menu button, the press and the
events rows' kinds, in the same change as the code; `docs/plan/native-parity.md` its rows.

### 14.10 How 1d.3 is checked

- **The Core, against the web** (shared cases, generated by the web's own functions; none of these exists yet):
  `draft/move-days.json` (each weekday, with `on` today and before it: the days and the pickers' first day);
  `draft/move-words.json` (the menu's title for all to-dos, one of several, some of several; the moved notice for one,
  several, some changed elsewhere; the refusals; the accessible names); `draft/actions/` gains `snooze-one`,
  `snooze-a-mix` (lines left as they are), `snooze-some-changed` (one moved, one planned elsewhere since),
  `snooze-planned-elsewhere-since` (refused `Changed elsewhere`), `snooze-not-later` (refused `Pick a later day`),
  `snooze-nothing-to-move`, `undo-a-snooze-then-reopen` (the reopen accepted after the undo), `move-one`,
  `move-not-offered` (decided, or planned elsewhere since), `move-not-later`, `undo-a-move`, each applied by the
  server's own code with the Undo marker in `after`; `events/rows.json` (under a heading, with none, at the start of
  the page; a chip in this page's own section left out, one elsewhere on the page kept as `in Notes` and as `on this
  page`; a nested line in the section; another day page with and without a section; a document page; untitled;
  all-day and timed; the order; the anchor beside carried and brought lines; a chip in a to-do row, with its
  `taskId`); `events/targets.json` (`resolveLine`: a plain line, a line moved by cut and paste, an open to-do planned
  on another day, a done one, one whose to-do is gone, and a to-do with rows on several pages and none on its planned
  or finished day, which lands on the newest day page's row, before any page that is not a day page).
- **The values** (§14.2): `SuggestionHold` and `DayGuests` hold, in tests of their own in the hosted `native/Tests`,
  every rule the screen's hold and guest tests hold today, and the screen's tests pass unchanged.
- **The editor**: a guest with a tap is highlighted while pressed and nothing stays selected; a line, a guest with only
  buttons and a held guest are never highlighted; a touch on a guest's button is the button's; the `timed` column lines
  its rows' titles up at every text size; the label row; the scroll with no position still puts the row at the top
  (the seven tests unchanged), the third-down position, the scroll to a guest, and the tint of a line and of a guest
  (with Reduce Motion, no fade). In 1d.3b: the menu button reports its items, is disabled while held, goes under the
  small text when the two do not fit, at the largest text size and in landscape.
- **The screen** (hosted, the test server): `Move to` shows only with to-dos in the ticket, its menu's title and days
  per weekday; a day sends `snooze-draft` with the ticket after his words are saved and says `Moved to …`; its `Undo`
  brings `Skipped` back with its `Undo` and `Move to`, and that `Undo` then reopens; each refusal's words; `Move to`
  leaves with `Undo` when another action starts; at the account's midnight the notice goes with the day and nothing
  is sent from a calendar left open across it; a day picked in the calendar is sent after its dismissal completes, and
  a cancelled calendar shows the same notice again for 10 seconds; `Another day` only on skipped carried suggestions,
  `move-draft` sent, the row leaving with the answer, `Undo` bringing it back; a choice for a suggestion gone meanwhile
  sends nothing; the events rows on today, a past and a later day, their place with and without a heading (the label
  row) and beside suggestions, their words; a tap on the same page, to another day (the jump after its draw), and
  `Couldn't find that line` for a line gone on the same page and on another day; no tap for a row whose target is not
  a day page; the rows drawn while suggestions are held; the typed line kept in place when they come; the events line
  jumping to the rows.
- **On the simulator** (the seeded servers). **The events rows are seeded and tested on the morning server (3743)
  only.** It already has a chip dated today on yesterday's page (`Lunch with Kathy`), which becomes an events row on
  today's page; it gains an all-day event, a chip in a to-do row whose to-do is planned today, a chip under another
  heading of today's own page, and a chip on a document page. Its 1d.1 test
  `test_the_events_line_scrolls_to_the_events_heading` is rewritten in 1d.3a: the events line now lands on the first
  events row, a third of the way down. The draft's server (3744) gets no event, since an event dated today would add an
  events line to today's strip and move what `DraftUITests` measure; in 1d.3b it gains a carried to-do skipped on two
  earlier days, so `Another day` and `Move to` are seen (both menus, and the calendar from each). Light and dark, the
  largest text size (the notice with two controls at it), the press of the fold and of an events row, VoiceOver's
  custom actions in the accessibility inspector. If a `MorningUITests` test that measures the page's layout moves with
  the new rows, its numbers are taken again, with the reason.
- **The typing budget**, run with a page holding twenty events rows and a skipped suggestion with `Another day`: no
  variant may cost a keystroke anything that can be told from noise.
- **His data**, by him: `Move to` and `Another day` on his real draft, seen on the web after; his events rows against
  the web's.

### 14.11 What 1d.3 leaves out, and how it is cut

Left out, recorded:

- **Opening an event written on a page that is not a day page**: the app has no document page (Pages is absent); the
  row shows its place and has no tap. It gets one with Pages.
- **The web's row of day buttons** in the notice and under a band: the app uses the system's menu (the preface); the
  days, words and commands are the web's.
- **Drawing a move ahead**: the web strikes the band and holds `moved to Sat 11/28` for a second; the app waits for the
  server, as for every draft decision.
- **Moving from the draft offline**: waited for, like every action (`Not done · your text is kept`).
- **The `Skipped` notice after a failed move** is not brought back, as on the web: the skip stands, and tomorrow's
  draft offers the to-do again.
- **A notice held up while its picker is open**: the web's stays until closed; the app's is not paused, and after a
  cancelled calendar the same notice is shown again for 10 seconds.
- **Events rows whose anchor his typing removed** are drawn nowhere until the next state places them (the web draws
  them at the page's end): they are placed on the page's words when a state is drawn, as suggestions are.
- **`RemindersStopped`** under the events rows: the app has no reminders.
- **The web's screen for a later day without a page**, with its events (as in 1d.1).
- **A note in the band's place after a refused move** (the web's `noteFor`): the notice says it.
- **The focus hand-over** between suggestions' controls after a move (the web's `handFocusOn`).

**The cut.** This is more than one pull request should carry: a change to the list's selection that every line's tap
passes through, three new guest looks, a notice with two controls, two commands with their undos, and a navigation
that waits for another day's draw. It is built and merged in two parts, each of which he can use:

**1d.3a, the screen made smaller, and the events rows.**

- Builds: §14.2 (first, behaviour unchanged: the code moved as it is, then the values' tests); §14.3 (its check on
  the simulator first, then the highlight or its fallback); §14.7 (the events rows, their tap and the jump, the strip's
  events line pointing at them); of §14.8 the Core's events rows, `EventCollector`'s two fields, `DayEvent.taskId`,
  `broughtInsertIndex`, `LineTarget.resolve`, and the editor's scroll position, scroll to a guest, tint, `timed` and
  label kinds, ink and symbol; and, if the spike of §14.6 finds the small text must leave `secondaryAttributedText`,
  that move, behaviour unchanged.
- Its web pull request: `rowsFor`, `eventsAnchor`, `rowTime`, `backLabel` and `sectionTitleOf` out of
  `event-rows.tsx` into `event-words.ts` (`resolveLine` is already pure, in `page-refs.ts`); the fixture script writes
  `events/rows.json` and `events/targets.json`.
- Seeds: the morning server (3743) only, as §14.10 lists; rewrites `test_the_events_line_scrolls_to_the_events_heading`.
- Leaves for 1d.3b: everything of moving (no menu, command, notice control or guest menu button), and the draft's
  server untouched. Before 1d.3b is planned, the spike of §14.6 runs; its answer may add the small text's move to
  1d.3a.

**1d.3b, moving from the draft.**

- Builds: §14.4 to §14.6 (the menu of days, `Move to` with `snooze-draft` and its `Undo`, `Another day` with
  `move-draft` and its `Undo`); of §14.8 the Core's move days, words, `Command.snoozeDraft` and `Command.moveDraft` and
  the moved notice's reading; the editor's menu button at the end of a guest's small text and `sourceRect(ofGuest:)`, as
  the spike found; the UI's notice choices, the picker's cancel callback and the send after dismissal, `snooze` and
  `move` in `AppModel`, `ActionOrigin`'s notice, and the suggestion's `Another day` composed by `DayGuests`.
- Its web pull request: the Move to words (`moveLabel`, `movedNotice`, the two `Not moved` refusals, the accessible
  names) and `moveDays` with the pickers' first day, out of `day-draft.tsx` into `draft-words.ts`; the fixture script
  writes `draft/move-days.json`, `draft/move-words.json` and the `snooze-*`, `move-*`, `undo-a-snooze-then-reopen` and
  `undo-a-move` files of `draft/actions/`.
- Seeds: the draft's server (3744) gains the carried to-do skipped on two earlier days, and no event.
- Needs from 1d.3a: `DayGuests` and the cell's small-text layout; nothing of the events rows.

## 15. Slice 1e: Tasks, Upcoming, Calendar

Written 2026-11-30 against the web as it is (`src/routes/tasks.tsx`, `src/routes/calendar.tsx`,
`src/components/tasks-screen.tsx`, `calendar-screen.tsx`, `future-day.tsx`, `task-row.tsx`, `task-tree.tsx`,
`date-tag.tsx`, `blockers.tsx`, `todo-repeat.tsx`, `task-ticks.ts`, `use-day.tsx`'s ticks, `use-screen-today.ts`,
`navigation.tsx`, `src/domain/upcoming.ts`, `src/domain/task-tree.ts`, `src/domain/workspace.ts`'s `getDayView` and
`getCalendarTasks`, the phone rules of `src/styles.css`, `tests/task-ticks.test.ts`, `tests/v2-model.test.ts`,
`tests/v2-blank-tasks.test.ts`) and the app as built at the head of slice 1d.3b (`b41efa95`; the plans' Corrections and
Decisions of 1c, 1d, 1d.3a and 1d.3b bind here). Revised the same day after a builder's check of every claim against the
web and the code (`.superpowers/sdd/native-phase-1e/builder-check.md` in the coordinator's worktree): its four blockers,
twelve errors, ten decisions and twenty-one gaps are each settled below. §2's row said: "the three screens and the
system tab bar that holds them". What the web has is narrower than that row and the brief assumed, and the code wins:

- **Upcoming is not a screen.** It is one of four lists of the Tasks screen, chosen by a row of pills under its title:
  `Today`, `Upcoming`, `Open`, `Not today` (`tasks-screen.tsx:17-20, 45-57`). One screen, one row, one menu.
- **The Calendar is no month.** It is ten days as a list, one header per day, the day's page as a card, then the
  to-dos planned or due that day, with `Earlier`, `Later` and `Today` (`calendar-screen.tsx:12, 19-48`). There are no
  day cells.
- **Nothing on Tasks sets a Start or a Due date.** A Tasks row's menu offers `Plan today` (or `Bring back to today`),
  `Not today`, `Another day`, `Blocked by…` and `Repeat…` (`tasks-screen.tsx:121-136`). The web sets dates only in the
  To-dos database: a cell (`edit-todos`, `database-block.tsx:656`), the timeline (`set-task-dates`,
  `database-timeline.tsx:79`) or a new database row (`add-task`, `database-block.tsx:738-740`). §11's "setting them
  comes with Tasks (1e)" was wrong; see §15.14.
- **A tick on Tasks says `Done` with `Undo` on the web** (`task-row.tsx:17-18`), as a tick on the day page says `Task
  completed` (`page-editor.tsx:283`). 1c left the second out (§11.8); 1e.1 leaves the first out for the same reason
  (§15.6, D4).

### 15.1 The cut

Three sub-slices, in this order. Each can be used alone, and each plans as eight to eleven tasks.

| Sub-slice | Holds | Why here |
|---|---|---|
| **1e.1 Tasks** | The Tasks tab: its four lists (`Today`, `Upcoming`, `Open`, `Not today`), each row's circle, words and marks and the web's `⋯` menu (`Plan today`, `Bring back to today`, `Not today`, `Another day`, `Pick date…`), the notices with `Undo`, and a ticked to-do kept in place for a second; first, the notice's machinery lifted out of the day screen so two screens share it | It is where he plans beyond today: `Open` is every to-do not planned ahead, `Upcoming` every planned, start and due date after today, and the menu moves any of them. Every rule it reads is a pure function of the web's, several already ported (`DateTag`, `RowMenu.anotherDayOptions`, `plannedOn`), and every command it sends is one a row or the strip sends today |
| **1e.2 The Calendar, and a later day without a page** | The Calendar tab (ten days, the page card, the day's to-dos, `Earlier`, `Later`, `Today`, the future day's `Create page`), and on the day screen the web's `Planned or due this day` and events under "… hasn't happened yet" | Both read the same reading (`getCalendarTasks`) and the same events; neither shares the Tasks row (their to-dos are read-only squares). Second, because Upcoming already answers "what comes when" |
| **1e.3 `Repeat…` and `Blocked by…`** | The third group of a Tasks row's menu: the repeat editor (`set-todo-repeat`) and the blocker picker; the repeat mark and the `Blocked by` line become controls on both screens, as on the web | Two forms of their own; nothing in 1e.1 or 1e.2 waits on them. Brian may take 1f before it |

Why the cut is where it is: Upcoming is a list of the Tasks screen with the same row and menu as the other three, so
building it apart would build the row and its actions twice or leave a screen with three of its four pills. The
Calendar shares only the tab bar with Tasks. The two editors are forms with their own rules and words, which a Tasks
row only opens.

1e.1 is designed in full below (§15.2 to §15.12); 1e.2 and 1e.3 are outlined in §15.13, then designed in §16 (1e.2)
and §17 (1e.3, cut in two: Tasks' `Repeat…` and `Blocked by…` first, the day page's row second).

### 15.2 Goals, non-goals, anti-goals (1e.1)

**Goals.** The Tasks tab shows the web's four lists of his to-dos, each with the web's rule, order, outline (a sub-task
under its parent) and words. He ticks a to-do from any list; a ticked to-do stays in place, drawn done, for a second.
From a row's menu he plans it for today, sets it aside, brings it back, or plans it for another day, and the notice says
what happened with `Undo` while the server can still undo it.

**Non-goals** (each in §15.12 with its reason): the Calendar and a later day without a page (1e.2); `Blocked by…`,
`Repeat…` and the marks as controls (1e.3); setting a Start or a Due date (the web's Tasks cannot either); the notice
after a tick; a tap on a row opening its line; tags tinted in a title; the held changes' button, the status line and the
account menu on this screen; actions offline.

**Anti-goals.** The standing ones bind: the server stays the authority and nothing predicted is stored (only a tick is
predicted, as everywhere); one action out at a time, now for the whole app; a row's action is sent, waited for and said
in a notice with `Undo`, as on the day page; nothing on a keystroke's path (Tasks has no typing, works nothing out while
it is off screen, and the day screen's index does not grow for it); no search of `workspace.tasks` or `workspace.pages`
per row per state (every reading goes through `TodoIndex`, built once per state); no TypeScript, no web view; Apple
frameworks only; system components with their default look; every guard on a send's path says something (`Not done ·
your text is kept`, or the action's own refusal): nothing he chose ends in silence. For this slice also: a list whose
rows move under his finger (a ticked row leaving at once, a row shrinking when a mark goes); a list that freezes while
it is worked out on a year of pages; a menu that offers what the server will refuse for a reason the app knows; an
`Undo` the server will refuse for a reason the app knows.

### 15.3 What he sees

**The tab.** The second tab of the bar, `Tasks` with `checkmark.square`, as now (`AppTabs.swift:17`). It holds a
navigation controller whose root is the Tasks screen, in place of `Not in the app yet`. The screen is made when the tab
bar is made, and the tab bar keeps it as it keeps the day screen (`AppTabBarController.dayScreen`), so the reselect rule
of §15.7 can reach it; the tab's provider returns that navigation controller. The loop that makes the other places'
`NotInTheAppYetViewController`s skips Tasks; Calendar and Pages keep theirs.

**The title.** `Tasks`, the system's large title (`prefersLargeTitles`, `largeTitleDisplayMode = .always`), as the
web's `large-title` (`tasks-screen.tsx:44`). It collapses into the bar as he scrolls, as the system's does. The bar has
nothing else.

**With no copy of the workspace yet** (reachable: `RootViewController.Screen` shows the tab bar in phase `.ready` with no
workspace when nothing failed), the screen is only `Loading tasks…`, as the web's whole screen is then
(`tasks-screen.tsx:40`, which returns the sentence alone): the view's `contentUnavailableConfiguration` is
`UIContentUnavailableConfiguration.empty()` with that text, the navigation title is empty and the list is hidden. The
first copy replaces it with the title and the list.

**The four lists' control.** The list's first section holds one item and nothing else: a system `UISegmentedControl`
with four segments, `Today`, `Upcoming`, `Open`, `Not today`, in the web's order (`taskViews`, `tasks-screen.tsx:17`),
`Today` selected when the screen first opens (the web's default, `tasks.tsx:7-9`). It scrolls with the list, as the
web's pills are in the page's flow (`styles.css:823`), and takes no part in a list's diff (its section never changes).
At compact width it fills the row inside the list's margins; at regular width (iPad, the Mac) it keeps its own width at
the leading edge, as the web's pills do (`.pills` is a flex row that does not stretch). **From the accessibility text
sizes** (`preferredContentSizeCategory.isAccessibilityCategory`), where four titles do not fit a phone's width, the
same row holds instead a plain system button titled with the selected list's name and the system's pop-up indicator
(`showsMenuAsPrimaryAction`), whose menu holds the four names with a check by the selected one; the web's pills scroll
sideways then (`overflow-x: auto`), which the segmented control cannot. **Marked for Brian (D1, D19).** A changed
segment shows that list from the list's top (the offset back to the top, not animated).

**One list, four contents.** A plain `UICollectionView` list (`UICollectionLayoutListConfiguration(appearance: .plain)`,
as the day page's, `DocumentViewController.swift:399-403`), no separators between rows (the web's `.task-list` has none),
the whole screen scrolling as one. After the control's section, the selected list's sections:

| List | Sections | Each row | Empty |
|---|---|---|---|
| `Today` | one, untitled | a to-do planned for today: its date tag | `Nothing planned for today.` |
| `Upcoming` | one per date after today, ascending, titled with the date's long form, `Tue, Dec 1` (no year, as the web's `longLabel`) | a to-do with a fact on that date: what falls due, `Do`, `Start · Due`, … in place of the tag; ` · Not today` after it when the to-do is set aside | `Nothing planned, starting or due after today.` |
| `Open` | one, untitled | an open to-do not planned after today: its date tag | `No open tasks.` |
| `Not today` | one, untitled | a to-do set aside: its date tag; its words in the secondary colour | `Nothing set aside.` |

- No list has a count: the web shows none.
- **The empty state** is the one item of a second section, the system's `UIContentUnavailableConfiguration.empty()` as
  that cell's content configuration, with the web's sentence as its secondary text and nothing else (the web's
  `.empty-box`, `tasks-screen.tsx:142-144`): a screen-wide content-unavailable view would cover the control.
- **An Upcoming date's header** is the section's supplementary header (`UICollectionView.elementKindSectionHeader`, the
  system's `UIListContentConfiguration.header()`), a header to VoiceOver. **It does not pin**
  (`pinToVisibleBounds = false`, the list configuration's `headerTopPadding` left as the system's): the web's
  `h2.list-header` is in the page's flow and scrolls away (`styles.css:830-832`). **Marked for Brian (D20).**
- A to-do with facts on two dates has a row under each (`getUpcomingByDate`: "one row per task per date"). Its rows
  are one to-do: ticked, held and dimmed together (below).
- Nothing is folded. Pull to refresh asks the server, as on the day page (`UIRefreshControl`, `model.refresh()`). The
  Mac has no pull and no other refresh, as the day page there (§9).

**A row**, the web's `ListTaskRow` (`tasks-screen.tsx:105-140`) in the web's phone arrangement: one line of the circle,
the words and, at the line's end, the tag, the repeat mark and `⋯`, as the web's `.task-row` lays them out (a flex row
that does not wrap, `styles.css:493-495`: the box and the tag do not shrink, `.app-tag` is `white-space: nowrap`
(`:451`), and the title `flex: 1 1 0; min-width: 0; overflow-wrap: anywhere` (`:495, 537`) takes what is left and wraps,
never cut). In order:

- **The circle**, leading, as the day page's: the system's button with `circle`, or `checkmark.circle.fill` once ticked
  (the symbol replace transition, the light haptic), at least 44 points square, level with the middle of the words'
  first line. A tap ticks (§15.6).
- **The parent line**, above the words and in their column, only when **no ancestor** of the to-do is in this list
  (`outsideParent`, `task-tree.ts:75-76`; §15.5) and that parent's title is not blank after JavaScript's `trim()`: `↳
  Clean the garage`, footnote, the tertiary colour, one line, cut at its end (`ParentLine`, `task-tree.tsx:19-24`;
  `.task-parent`, `styles.css:504`). A sub-task nested under a listed parent or grandparent has none.
- **The words**: the to-do's title as stored, body text, wrapping by word and inside a word too long for the line, never
  cut and with no line limit; in the label colour; the secondary colour when the list's row is set aside (below:
  `Not today`, and a set-aside to-do's rows in `Upcoming`; `.task-row.is-paused .task-title`, `styles.css:465`); the
  tertiary colour struck through while a ticked to-do is held (`.is-done .task-title`, `styles.css:540`); the tertiary
  colour while an action on its to-do is out. A `#tag` in a title is drawn as words (the web tints it; §15.12).
- **`Blocked by`**: under the words, in their column, `Blocked by Buy paint` or `Blocked by 2`, footnote, the secondary
  colour, one line cut at its end (`BlockedMark` inside the title, `tasks-screen.tsx:116`; `.blocked-mark-words`,
  `styles.css:962-963`). Words, not a control (D16). **When it goes** (the blocker was ticked, here or elsewhere), its
  line keeps its height, drawn empty, until he next scrolls the list, as the web's `is-held` mark does
  (`blockers.tsx:35-48`, `styles.css:964`), so the rows under it do not move under his finger (D23).
- **The tag**: footnote, the secondary colour, one line, never cut, after the words at the line's end, level with the
  words' first line: the web's `taskDateTag` with the planned day (`DateTag`, `date-tag.tsx:7-11`): `Due Fri`, `Start
  tomorrow · Due Sun 12/6`, `Was due Mon`, `Unscheduled`, or none. **Red** (the system's red, as a page row's) when the
  Due date has passed (`deadlinePassed`, `.app-tag.warn`); unlike the strip, the web's Tasks tag is red then. In
  `Upcoming` the label (`Do · Due`) replaces the tag, red under the same rule. **The web draws these as grey pills with a
  clock symbol** (`.app-tag`, `styles.css:451-464`); the app draws the words alone, as its strip and its page rows do
  (D15). **From the accessibility text sizes** the tag goes on a line of its own under the words (and `Blocked by`), at
  their leading edge, wrapping if it alone is wider than the column: at those sizes a nowrap tag beside the words leaves
  them a word or less a line. Below those sizes it is always at the line's end, as on the web (D6).
- **` · Not today`** after the label, in `Upcoming` only, for a set-aside to-do (`tasks-screen.tsx:118-119`), the same
  footnote words; the web's is an outlined pill (D7).
- **The repeat mark**: the `repeat` symbol after the tag, at the footnote's size, in the tertiary colour (`.repeat-mark`
  is `--ink-3`, `styles.css:1102`), on a to-do that is a repeat's current one and is not drawn done (`!done && repeat`,
  `tasks-screen.tsx:120`). On the web it is a 24 px button opening the repeat editor; here it is a mark (D16). It sits on
  the words' first line, and leaving when ticked changes no row's height.
- **The `⋯` button**, trailing, level with the words' first line: the `ellipsis` symbol in the secondary colour, a
  44-point target around it, opening the row's menu (§15.6). The web's phone row shows it always (the hover rule hides
  it only with a fine pointer, `styles.css:655-660`); the app shows it at every width.
- **The outline**: a sub-task whose parent (or nearer listed ancestor) is in the same list comes right after it
  (`asTaskTree`, §15.5), indented one level per step of depth. **Below the accessibility sizes a level is the distance
  from the row's leading edge to where its words start** (the circle's width, at the current text size), so a
  sub-task's circle stands under its parent's words: the web's 30 px a level is that very rule (box 20 + gap 10,
  `styles.css:496-499`). **At the accessibility sizes a level is a fixed 20 points**, so a sub-task's words keep room
  to wrap. The row's own view pads its leading edge by depth times a level; the list cell's
  `indentationLevel` is not used (its default step, 10 points, is not the rule). Depth is not capped, as on the web; the
  words keep wrapping in what is left.
- **What a tap on a row does: nothing.** The web's row is no link (`tasks-screen.tsx:114`); its controls are the box and
  `⋯`. Cells are not selectable (`allowsSelection = false`). §15.12 records the jump to the line as left out.
- Each row is at least 44 points tall with its content centred; the words have 9 points above and below them, the web's
  `.task-title` padding (`styles.css:537`).

**A ticked to-do is held, by to-do** (the web's B72, `task-ticks.ts:3-9`): every row of that to-do in the list shown
(in `Upcoming` it may have several) is drawn done at once and stays in its place for **one second from the tap**, then
leaves when the lists are worked out again. A tap on it in that second reopens it (a second tap under half a second is
dropped, as everywhere) and ends its hold. The web holds a row while its tick is saving and for a second after the
answer (`use-day.tsx:809-820`: a tick is in the map, and `heldWorkspace` holds, from the tap), and holds a tick made on
any screen of the tab; the app holds from the tap for one second, and only ticks made on the Tasks screen, since the
app's tick does not wait for the server (1a) and a row held until an offline tick is answered would stay for hours
(D3). **A held row offers no action** (its `⋯`, swipe and context menu are disabled): the web's offers its menu, and a
`Plan today` there plans a done to-do, which the server takes (`planOn` checks no status, `workspace.ts:579-596`) and
which then shows in no list.

**A row an action moves out of its list** (`Not today` out of `Today` and `Open`, a day of `Another day` out of `Open`,
`Bring back to today` out of `Not today`) leaves with the state that holds the answer, not before, as a strip's row does;
`Undo` brings it back the same way. The notice says where it went.

**While an action is out** (here or on the day screen): every row of the acting to-do has its words in the tertiary
colour (only for an action of this screen); every row's `⋯`, swipe and context menu is disabled (the system's dimmed
look on `⋯`); the circles still tick (a tick is not an action).

### 15.4 How it is drawn

**The list is UIKit; each row's content is SwiftUI**: a `UICollectionView` list with a diffable data source; each row a
`UICollectionViewListCell` whose `contentConfiguration` is a `UIHostingConfiguration` holding the row's SwiftUI view,
`TaskRowView` (`native-app.md` §4 allows SwiftUI inside a cell "where the cell holds no editable text"; a Tasks row holds
none). **There is no precedent in the app**: `UIHostingConfiguration` is used nowhere in `native/` yet, and the strip
above the day's page is a `VStack` hosted by its own controller (`DayFactsHostingController`, `DayFactsView.swift`), not
a list.

Weighed for a list of several hundred to-dos:

| | UIKit list, SwiftUI row (chosen) | SwiftUI `List` | UIKit list, system content configuration |
|---|---|---|---|
| Diffing hundreds of rows | the diffable data source by item id; changed rows reconfigured | SwiftUI's identity diff; scroll position and a held row less in the app's hands | as the first |
| Cell reuse | the list's | the `List`'s | the list's |
| The web's row (one line: circle, wrapping words, trailing nowrap tag and mark, `⋯`; a line above the words) | an `HStack` and a `VStack`, as the web's flex | the same | no place for a trailing tag beside wrapping words, nor a line above them |
| `⋯` menu | SwiftUI `Menu` in the row | the same | a trailing `UIButton` accessory |
| Swipe actions, context menu | the list's providers, as 1c's swipe | `swipeActions`, `contextMenu` | the list's |
| VoiceOver custom actions | on the row's words element | the same | `accessibilityCustomActions` |
| Largest text size | SwiftUI's own wrapping | the same | the system's |

`native-app.md` §4 keeps structure, navigation and sheets in UIKit; the system's content configuration cannot hold the
web's row. So the structure is UIKit and the row's inside is SwiftUI.

**What is reused, and what is new.**
- **Reused as it is**: `AppModel.tick`, `plan`, `act`, `undo`, `offersUndo`, `holdUndoSlot`; `NoticeView`; `DayCalendar`;
  `DateTag`, `Blockers.words`, `RowMenu.anotherDayOptions`, `DayFacts.planNotice`; `TodoIndex`.
- **Reused by moving**: `DayFacts.anotherDayMenu(today:)` (`DayFacts.swift:99-106`, `private static`) becomes a public
  `RowMenu.anotherDayGroup(today:) -> RowMenu.Group` in `RowMenu.swift`, which `DayFacts` then calls (its cases
  unchanged); the notice's machinery of the day screen becomes `ScreenNotice` (§15.6).
- **New**: `TaskRowView`. The strip's `FactRowView` (`private struct`, `DayFactsView.swift:407`) stays as it is and is not
  shared: its tag goes under the words whenever they do not fit (`ViewThatFits`), which is the strip's rule, not the
  web's Tasks row's.

**Checked first** (the first UI task, on the simulator, with a fixture of 1,000 rows, before the screen is built on it),
since SwiftUI content in a list cell has no precedent here: (a) a tap on `⋯` opens its menu and nothing else; (b) the
trailing swipe opens, and a tap on the circle neither selects the cell nor starts the swipe; (c) a touch and hold on the
row opens the list's context menu, and on `⋯` its own menu; (d) VoiceOver meets the circle, the words (with their custom
actions) and `⋯` as three elements, and the custom actions run; (e) at `accessibilityExtraExtraExtraLarge` the row grows
to its content and the list lays itself out again when the text size changes; (f) the time to create and lay out the
first screen of cells, and the hitch ratio of scrolling the whole list (`XCTOSSignpostMetric.scrollingAndDecelerationMetric`),
are recorded. **Fallback** if (a) to (e) cannot all hold: the row is a UIKit view of the app's own in the cell (labels in
stacks, system text styles and colours, the same arrangement), and the report says which failed. Recorded either way.

### 15.5 The readings

All four lists are worked out from `model.workspace` (the server's copy with this model's ticks replayed over it) and a
`TodoIndex` of it, **off the main actor**, only while the Tasks screen is on screen, and **only when the workspace drawn
has changed** since the last reading (or today moved, a hold ended, the segment changed): a state that changes only the
phase, the offline flag or the counts brings no reading. `today` is `model.today` (the account's day; the web's is the
device's). The Tasks screen does not move `model.today` itself: the day screen's timer (`DayViewController`'s
`dayTimer`) and `RootViewController.sceneBecameActive` call `checkToday`, and the day screen exists from launch.

**`Today`** (`getDayView(state, today).planned`, `workspace.ts:1952-1982`; `tasksOnDay`, `:125-137`): today's day page
by the web's rule (`dayPage`, `workspace.ts:86`: the first page of type `daily` with that date whose `trashedAt` is
falsy, so an empty stamp is not in Trash; the Core's `Workspace.dayPage` differs on that stamp, as `DayFacts.swift:54-56`
notes, so the reading uses the web's); its plan rows in document order (a nested row right after its parent), each
to-do once (its first row), the first to-do of the workspace with that id, open, and not blank (`isBlankTask`, a title
empty after JavaScript's `trim()`, `workspace.ts:483`). With no such page, none. `paused` is not tested, as on the web.

**`Open`** (`openPool`, `workspace.ts:1958`): every to-do of the workspace, in the workspace's order, that is not blank,
open, not set aside (`!paused`), and whose planned day (`plannedOn`: the newest live day page holding a plan row of it)
is today or earlier, or none (a to-do whose only rows are on a template or in Trash is unplanned).

**`Not today`** (`paused`, `workspace.ts:1979`): every to-do, in the workspace's order, not blank, open and set aside.

**`Upcoming`** (`getUpcomingByDate(workspace, tomorrow)`, `upcoming.ts:12-35`): for every to-do open and not blank, its
three facts: `do` its planned day, `start` its Start date (`attentionOn`), `due` its Due date (`deadlineOn`); each fact
on tomorrow or later puts the to-do under that date, once, its kinds in the order met (do, start, due). Dates ascending;
under a date the to-dos by `createdOn`, then by id, both with `localeCompare` (below). The row's label (`upcomingLabel`,
`tasks-screen.tsx:25-29`): the kinds named `Do`, `Start`, `Due`, joined by ` · `, in the order `Do, Start, Due`, or `Do,
Due, Start` when the Due date is two days or less after today (`daysBetween(today, due) <= 2`, past included). A
set-aside to-do is in it.

**The order's comparison.** `createdOn` is compared as the stored string (`raw["createdOn"]`), not as the Core's parsed
`TodoTask.createdOn` (nil where the string does not parse; the web compares the string, `''` when absent). Both keys use
the web's `localeCompare`, which is ICU's collation in Node's default locale. The fixture script sets `en-US`
explicitly, and the Core implements that order for ASCII (punctuation and symbols before digits, digits before letters,
letters by their lowercase first and then lowercase before uppercase), which is every id form the app meets: UUIDs,
`<repeat id>.<date>`, `editor-task:n1`. A non-ASCII id falls back to code units (recorded). `tasks/lists.json` holds ids
with `-`, `.`, `:` and capitals so the two are seen to agree.

**Each list holds a to-do once.** `workspace.tasks` can hold two to-dos of one id; the web lists both (React warns of
the key); the app keeps the first (`TodoIndex.task`'s rule), since a diffable snapshot cannot hold one item twice
(recorded).

**The outline** of every list, and of each date's rows (`useTaskTree` over the list, `task-tree.tsx:10-13`):

- `taskAncestry` (`task-tree.ts:11-41`): **every page not in Trash** is walked (`if (page.trashedAt) continue`,
  `:17`): day pages, documents, **every page of type `template`** (the day template, each database's row template, the
  subpage templates), and a draft page, whose document reads as no blocks. On each page each to-do's first row counts,
  and its ancestors are the to-do rows above it, nearest first, never itself. A to-do's page for this is: the one holding
  a row of it of type `daily` dated its planned day, else the newest day page holding a row of it (ties: the first in
  the workspace's page order), else the first page in that order holding one. This is wider than `TodoIndex`'s live
  pages (`isLive` leaves out templates and drafts), so the index walks the template pages for it, only when asked
  (below).
- `asTaskTree` (`task-tree.ts:46-80`): a row's parent is its **nearest ancestor that is in the list** (`:48`); a loop of
  parents is broken at the row whose page's date is oldest (ties: the later in the list); then the rows are placed in
  the list's order, each followed by its children in the list's order, depth one more each level. **A parent line
  (`outsideParent`) is given only to a row with no listed ancestor at all**, and is then its nearest ancestor
  (`parents[0]`, `:75-76`): a child whose parent is not listed but whose grandparent is nests under the grandparent and
  has no parent line. Children placed under a parent, and rows placed by the last loop (`:78`), have none.

**A row's facts** (from the index; the to-do as the workspace holds it, not as held):

- the tag: `DateTag.text(for: task, today: today, pageDate: today, planned: index.plannedOn(id))`, already held to the
  web's (`fixtures/core/dates/tags.json`), and `passed` (`deadlinePassed`);
- the repeat: `index.repeatRule(of:)`'s `markName`, when the row is not drawn done;
- `Blocked by`: `Blockers.words(index.blockers(of:))`;
- the parent line: the parent to-do's title, from `index.task(_:)`, none when blank;
- **set aside is the list's, not the to-do's** (the web's `paused` prop, `tasks-screen.tsx:81, 98, 105, 125-126`):
  false in `Today` and `Open` (a to-do set aside and then typed again on today's page is in `Today` as not set aside),
  `task.paused` in `Upcoming`, true in `Not today`. The words' colour, ` · Not today` and the menu's first item read it.
- the menu (§15.6): one of four values made once per reading (set aside or not, planned today or not, for today), shared
  by every row they fit, never one per row.

**The hold** (`heldWorkspace`, `task-ticks.ts:46-55`): while a to-do is held, it counts as open for which list it is in;
everything else about its rows is read from the workspace as it is (the web reads the marks from the unheld workspace:
`useWorkspace` in `ListTaskRow`).

**What the Core gains** (`DaythreadCore`, Foundation only, every value equatable and `Sendable`):

- `TodoIndex(_:reusing:ancestry:)`: a new parameter, `ancestry: Bool = false`. With it, the same walk records each row's
  ancestor to-do ids (nearest first) and each page's plan rows in document order, and also walks the pages of type
  `template` for the ancestors (and drafts, which add nothing); it answers `ancestry(of:) -> TaskAncestry?` (the web's
  `Ancestry`: `parents`, and `fromDay`, the chosen page's date when it is a day page) and `planRows(onPage:)`. Without
  it nothing is recorded or walked more: **the day screen's indexes are built as today** and pay nothing. The page
  choice reads the index's own rows and `plannedOn`; nothing searches `workspace.pages` per to-do.
- `TaskTree.rows(of ids: [String], ancestry:) -> [TaskTree.Row]` (`id`, `depth`, `outsideParent`): `asTaskTree`, with a
  children map in place of the web's nested scan (the same order; the web's `place` is quadratic). The loop breaking
  stays the web's.
- `TaskLists`: `enum View { case today, upcoming, open, notToday }`; `static func of(_ view: View, in workspace:
  Workspace, index: TodoIndex, today: LocalDate, holding held: Set<String>) -> TaskLists` with `sections: [Section]`
  (`date: LocalDate?`, `title: String?`, `rows: [Row]`), `empty: String`, and `menus` (the four `RowMenu`s by their key).
  A `Row` holds `id: TaskLists.ItemID` (a struct: the view, the date in `Upcoming`, the task id; never parsed from a
  string), `taskId`, `words`, `depth`, `parentWords`, `tag`, `tagPassed`, `setAside`, `repeatName`, `blockedBy`,
  `menuKey`, and its VoiceOver words (§15.8). `func rows(of taskId:) -> [ItemID]` (every row of a to-do, for the tick,
  the hold and the dimming) and `func lists(_ taskId:) -> Bool`. Strings and ids only.
- A Tasks row's menu **is a `RowMenu`** (`groups`, `swipe`, `more`), made by `RowMenu.tasks(setAside:plannedToday:today:)`:
  its first group the one item, `Plan today` or `Bring back to today` (both `.bringToToday`, worded by the list) or `Not
  today` (`.notToday`); then `RowMenu.anotherDayGroup(today:)`, built from `anotherDayOptions` plus `Pick date…` as the
  strip's is, never through `RowMenu.of` (which leaves out the page's own day and lifts `Tomorrow` into the first group,
  `RowMenu.swift:57-83`: the day row's rule, not the web's Tasks, whose `anotherDayItems` filters nothing,
  `task-row.tsx:41-50`); `swipe` the first item with the short title `Plan today`, `Bring back` or `Not today`; `more` the
  Another day items and `Pick date…`.

**What it costs, the bar, and when it is measured.** Today's figures (`docs/plan/native-phase-1d3b.md`, "Cost,
measured"; Debug, the iPhone 17 simulator, an M4 Mac, the typing fixture of 3,000 to-dos on 300 day pages with a year
of stored drafts): a state drawn on the day screen costs 131 to 134 ms on a 300-line page with no draft and 155 to 170
ms with one. **Before the Tasks screen is built** (the plan's measurement task, on the same fixture, simulator and build,
the same lock and watchdog), and against a bar:

| Measured | Bar |
|---|---|
| A state drawn on the Tasks screen, off the main actor: the index with ancestry and `TaskLists.of` for `Open`, then for `Upcoming` | median at most 150 ms (no more than the day screen's own state drawn) |
| The same state's work on the main actor: the snapshot applied and the changed rows reconfigured, for `Open` with every to-do of the fixture's that it lists | median at most 16 ms (one frame) |
| The first layout of that `Open` list on screen (cells made and laid out) | median at most 100 ms |
| The day screen's state drawn (300 lines, `placed` and `off`), before and after the Core's change | unchanged within the runs' spread (the index is built as today without `ancestry`) |

If a bar is missed, the plan stops before the screen's task and reports, with the cause. The remedies, in order: keep
each page's part of the index between states (a page's document rarely changes; 1d.1's named remedy); apply only the
sections that changed and reconfigure rather than replace; build the rows' cells lazily (they are). **His device** is
checked by him at the end: a scroll of `Open` and a tick, with no hitch he can see. **No spike is needed before
planning**: the reading's risk is measured by the plan's first task, the cell's by §15.4's check.

**Off the main actor, exactly.** When a reading is due, the screen takes a number, and a detached task builds the index
(`reusing:` the last, which lends its parsed drafts, `ancestry: true`) and the selected view's `TaskLists`, and hands
both back; the main actor applies them only when their number is still the newest asked and the owner they were made
under is still the state's. The last index and the workspace it is of are kept, so a segment change or a hold's end
reuses it. Until the first lists arrive the screen shows the last it had.

### 15.6 What a tap does

**The circle** ticks, **the same code path as the day page's**: `model.tick(taskId:)` (`AppModel.swift:272`), so the
outbox, the prediction drawn in the tap's frame, the light haptic, the 500 ms guard and the merge of a held tick are
1a's. A tap on a held (done) row sends `open`. In the tap's turn the screen records the hold **by task id** and
reconfigures **every item of that to-do** (`TaskLists.rows(of:)` of the lists applied), each drawn with the status read
once from `model.workspace`; it works no list out then. The hold's timer: one per tap, by a token (as the web's
`settleTick`): a later tap on the same to-do replaces it; it runs while the screen is off screen; when it ends off
screen, the lists are worked out when the screen next appears. VoiceOver: the circle is a button `Mark <words> done` (the
web's label, `tasks-screen.tsx:115`), value `done` or `not done`. **No notice after a tick** (the web says `Done` or
`Reopened` with `Undo`, `task-row.tsx:18`): the tick is queued and may be answered much later, as 1c decided for the day
page (§11.8), and the engine publishes no acknowledged tick's operation (D4).

**The row's menu** (`⋯`), the web's groups in its order (`tasks-screen.tsx:121-136`):

| Group | Items |
|---|---|
| first (no title), exactly one item | `Plan today` when the to-do is not planned today and the list's row is not set aside; `Bring back to today` when the row is set aside and the to-do is not planned today; `Not today` when it is planned today |
| `Another day` | the web's `anotherDayItems` (`task-row.tsx:41-50`): every option of the weekday (`Tomorrow · Fri 11/27`, `This weekend · Sat 11/28` Monday to Thursday only, `Next week · Mon 11/30`; never two for one date; `Tomorrow` even when it is planned tomorrow), then `Pick date…` |

The web's third group (`Blocked by…`, `Repeat…`) is 1e.3's (D16). The menu is built when it is opened (SwiftUI's `Menu`
builds its content then) from the row's `menuKey` and the screen's four menus, so a state builds no menu per row.

**The same actions, other ways in** (the app's, as on the day page; D5):

- **A trailing swipe**: the first group's item, titled short (`Plan today`, `Bring back`, `Not today`), then `More`,
  which opens the system's action sheet holding the `Another day` options and `Pick date…` and the system's `Cancel` (1c's
  `More`, a popover from the row on a wide screen). No full-swipe action. None on a held row, none while an action is
  out. The Mac has no swipe.
- **A touch and hold on the row** (a secondary click on the Mac): the list's context menu holding the same groups as
  `⋯`. The day page could not use the list's context menu because its rows are text views (§11.3); a Tasks row has none.
- **VoiceOver**: the same items, flattened, as custom actions of the row's words.

**What each sends, its notice, its Undo.** Every one is sent and waited for as the strip's actions are (§12.4): his
words on the day page committed and handed over first (below), then the command on the copy's revision with
`readsBeyond: true`, a stale copy loaded and the command sent once more; the screen holds the action as out until the
state that holds the answer has arrived.

| Item | Path | Command | Page not overtaken | Notice (8 s, `Undo` under §11.5's rule) |
|---|---|---|---|---|
| `Plan today`, `Bring back to today`, today picked | `AppModel.plan` (`AppModel.swift:737`), the strip's | `{ "type": "plan-task", "taskId", "date": <today>, "today" }` (no `from`; `planOnAction`, `plan-on.ts:7-9`) | today's live day page, or else the to-do's own page (`sourcePageId`), or none | `On today` |
| a day of `Another day`, a later day picked | the same | the same with `date` that day | that day's live day page, or else the to-do's own page (`sourcePageId`), or none | `Moved to Sat 11/28` (the short form, `planOnNotice`, `plan-on.ts:12-14`) |
| `Not today` | `AppModel.act(.notToday, …)` (`:711`), the day row's, its `pageId` made optional | `{ "type": "not-today", "taskId", "date": <today>, "onlyThisDay": true }` (the day row's form, `row-menu-model.ts:66`; see D18) | today's live day page, or else the to-do's own page (`sourcePageId`), or none | the day row's words (`RowNotice`): `Not today — won’t carry over` (then ` · due Fri still tracked` with a Due date), or `Removed from Thu · still planned for Fri` when the to-do was planned elsewhere meanwhile |
| `Undo` | `AppModel.undo` | `{ "type": "undo", "targetOperationId" }` | as its action's | `Undone` (4 s, no button) |

- **`Not today`'s form is the day row's, not the web's Tasks'** (D18). The web's Tasks sends no `onlyThisDay`
  (`task-row.tsx:27-31`). On the server (`workspace.ts:1221-1229`), with `onlyThisDay` a to-do is set aside only when
  it is still planned on the date; without, always; both remove its plan rows from that day's page. The menu offers `Not
  today` only when it is planned today, so the two agree, but for a race: another device planned it for Friday after the
  list was drawn. Then the web's form sets aside a to-do planned for Friday, which he did not mean; the app's only takes
  it off today's page (receipt `Removed from the day`) and says so. This needs no new command and no new notice words:
  `act` already sends and words it; its `pageId: String` becomes `String?` (nil: no page to wait for).
- **What the server does**: `plan-task` (`planOn`, `workspace.ts:579-596`) makes the day's page when it has none
  (`ensureDay`, `:677-690`: a fresh page, `day:<date>:2`, when the day's page is in Trash, the one in Trash kept for
  Restore), plans the to-do there (a row it already has on that page becomes its plan row, else a new plan row at the
  day's insert place), removes its plan rows from later day pages, and unsets `paused`; a plan row on an earlier day
  stays as history (so a to-do planned today and moved to Monday keeps today's row, drawn `Moved to Mon 11/30` at
  regular width).
- **Today's page in each of its states** (`DayContent.content(for: today, …)`): the menu is not tied to a page, so
  every state sends, and none is silent:

  | Today's page | `Plan today` / `Bring back to today` | a later day | `Not today` |
  |---|---|---|---|
  | live (`.page`) | sent, that page not overtaken | sent, the later day's live page (or the to-do's own, or none) not overtaken | sent, today's page not overtaken |
  | being asked for (`.askingForToday`: the engine's own `ensure-day` is in the outbox) | sent with the to-do's own page not overtaken (none when it has none): the outbox's `ensure-day` goes first in the same pass, so the command finds the page | sent | not offered (nothing is planned today without a page); a race sends it with the to-do's own page not overtaken (or none), and the server sets aside or answers `Removed from the day` |
  | in Trash (`.inTrash`) | sent with the to-do's own page not overtaken (none when it has none); the server makes a fresh today's page (as `Add a new page` would), as the web's does; the day screen then shows it (D24) | sent | as above |

  The strip, by contrast, sends nothing while today is being asked for (`DayViewController.swift:1338-1357`); that stays
  the strip's.
- **`Pick date…`** opens the calendar the strip's `Pick date…` opens (`DayCalendar.picker`): nothing selected, today
  the first day that can be picked; a popover from the row's `⋯` on a wide screen, a sheet on the phone. Cancelling
  sends nothing. The choice is sent once the calendar's dismissal has completed (§14.4's path); a day before today by
  then (a calendar left open across midnight) is not sent and says `Not done · your text is kept`.
- **His words first.** Before any action or `Undo` from Tasks, what he composes on the day page is committed and his
  words handed over: leaving the Today tab already did both (§15.7), and `handOverHisWords` hands over whatever is
  queued.
- **`still`**, asked once his words are handed over (as the strip's `isListedAside`): `TaskLists.holds`, whether the
  list he acted from lists the to-do (in `Upcoming`, under any date) by the rule `TaskLists.of` lists it, read on the
  main actor from `model.workspace` and an index of it (the shown lists' one when they were read at the state drawn
  now, by its published number and replayed records, with no workspace compared; else built then, `ancestry: false`,
  since membership needs no outline), with the held set; and, for the first group's item, the same item still offered
  (planned today or not unchanged). False: nothing is sent and the notice says `Not done · your text is kept`.
- **Refusals and failures**, each with no `Undo`, nothing changed, 6 s: offline, a failure, a refusal of the server, a
  page not overtaken that still has a draft after the pass, `still` false: `Not done · your text is kept` (the app's one
  words for an action not done, as the strip's; the web's Tasks says its save bar's error instead, D10). The account
  changed while it was out: nothing is said, as on the day screen, since the screen it was made on now shows another
  account (§15.7).
- **`Undo`**: offered only while nothing of his waits to be sent and the server's slot is this action's
  (`model.offersUndo`, §11.5), withdrawn for good the moment that stops; sent and waited for; refused for a later
  change: `Can't undo · changed since` (6 s); failed: `Couldn't undo · your text is kept` (6 s). Every row of its to-do
  is dimmed again while it is out, when it is still listed.

**The notice** is `NoticeView`, one per screen: the Tasks screen holds its own above its navigation controller's view
exactly as the day screen does (`DayViewController.swift:402-406`; on a phone under the status bar, at regular width
under the bar). A notice stays with its screen when he changes tab (its time runs on); while it offers `Undo` it holds
the server's slot through `holdUndoSlot`, so an answer's `set-draft` waits, bounded by the notice's time, even after he
left the tab (accepted: the day screen's notices do the same). Under VoiceOver a notice offering `Undo` has no time
limit; an `Undo` of that kind that uses the server's slot is given up when its screen stops being shown, or at once
when it is said while its screen is not shown (an answer that came back after he left), which ends the wait; its words
are still said. A skip's `Undo` and its `Move to` hold no slot and stay (the fix wave's ruling, narrowed in review).

**One action at a time, for the whole app.** Today the day screen holds its own (`actionOut`,
`DayViewController.swift:252`). From 1e.1 the model holds it: `AppModel.beginAction(for holder: AnyObject) -> Bool`
(false when another holder has one out) and `endAction(for:)`, with an observable `actionIsOut: Bool`, beside
`holdUndoSlot(_:for:)`. Each screen starts an action (or an `Undo`) only when `beginAction` answers true and ends it
when its answer is said; a screen gone ends its own (its `deinit`, as the slot's hold). The Tasks screen disables its
`⋯`, swipes and context menus while `actionIsOut`; the day screen's controls are not drawn held for another screen's
action: they are drawn as they are while Tasks has one out (one tab tap reaches them meanwhile), and a choice there is
refused in silence by the app-wide gate for that one round trip, as a second action on one screen is today (D8).

**The lift out of `DayViewController`, exactly** (Task one of the plan, behaviour unchanged, the code moved before any
new test, as 1d.3a's `SuggestionHold` and `DayGuests` were):

- **`ScreenNotice`** (internal, `DaythreadUI`, a `@MainActor final class`, one per screen) owns what is the same on
  every screen:
  - the `NoticeView` (`notice`), and showing a notice: `show(_ notice: Notice, offering offer: Offer?)`;
  - `Offer` (`operationId: String`, `usesSlot: Bool`): the operation the shown `Undo` names, and whether that `Undo` is
    the server's slot (a `.server` or `.snooze` undo) or not (a skip's `.reopen`); `offer: Offer?`, set by `show`,
    cleared by `forget()`;
  - following the slot: for an offer that uses it, `followUndo` (`DayViewController.swift:1192-1204`, moved), which
    withdraws the notice's `Undo` for good once `model.offersUndo` is false and then calls `onWithdrawn(operationId)`;
  - the slot's note: `noteSlot()` (`noteUndoSlot`, `:1210-1216`, moved), holding `model.holdUndoSlot(_, for: self)`
    while `actionIsOut()` or the shown offer uses the slot; it lets go in its own `deinit`;
  - the generic word for an action's answer: `say(_ acted: RowActed) -> Offer?` (`say(_: RowActed, …)`, `:1161-1173`,
    less its `Acted`): `.done` shows the words with `Undo` when `model.offersUndo`, and returns the offer; `.notDone`
    shows `Not done · your text is kept`;
  - the `Undo` tap's check: `take(_ operationId: String) -> Bool`, true when that offer is the shown one and, for one
    that uses the slot, `model.offersUndo` still holds (else it withdraws the `Undo` and answers false); it forgets the
    offer either way;
  - showing an `Undo`'s answer: `said(_ answer: Notice)`.
  It is made with `init(model: AppModel, sleep:, voiceOverRunning:, actionIsOut: @escaping @MainActor () -> Bool,
  onWithdrawn: @escaping @MainActor (String) -> Void)`.
- **Each screen keeps** what only it knows: its origins (the day screen's `ActionOrigin`; the Tasks screen's task id);
  what an `Undo` sends (the day screen's `UndoOf` stays there whole: `.server`, `.reopen(DraftTicket)` through
  `model.reopen`, `.snooze(operationId:back: Skip)`; Tasks has only `.server`); the refusal words by origin (the day
  screen's `RowNotice.cantUndo` or `DraftNotice.cantUndo`, `:1235-1239`; Tasks' `RowNotice.cantUndo`); what an action
  dims and dims again (`document.actingRow`, `factsModel.acting`, the suggestion or the fold; Tasks' rows of the to-do);
  what an `Undo` brings back (the day screen's `Skipped` notice after a snooze's `Undo`, its `showSkipped`, `Skip` and
  `skipShown`); `stillShows`. The day screen's `noticeOf: Acted?` stays, now keyed to `ScreenNotice.offer` by
  `operationId`, and is cleared in `onWithdrawn`.
- **Proved unchanged by** the hosted tests that pin the notice and its `Undo` today, run before and after the move with
  no assertion changed: `RowActionTests` (a row's notice, `Undo`, its withdrawal when he types, ticks or the slot
  moves), `DayFactsActionTests` (the strip's), `DraftDecisionTests` (an apply's `Undo`, a skip's `reopen-draft` that
  stays, the slot held for `set-draft`), `DraftAskTests` (`set-draft` waiting on the slot), `DraftMoreOpenTests`
  (`Added`), `DraftMoveToTests` and `DraftAnotherDayTests` (a move's `Undo` bringing `Skipped` back), `NoticeViewTests`
  and `EventJumpTests` (`Couldn't find that line` replacing a notice). Then `ScreenNotice`'s own tests: an offer shown,
  followed and withdrawn; one that does not use the slot is not withdrawn when the slot moves; the slot held while an
  action is out and let go in `deinit`; `take` false after a withdrawal.
- **The action gate** above replaces the day screen's own check (`actionOut == nil`) wherever an action or an `Undo`
  starts, in the same first task, with a test that one begun on one holder refuses another's and that a holder gone
  lets go.

### 15.7 The tab bar and the three places

- **Today** is unchanged when tapped (`AppTabBarController.swift:47-55`). **Leaving it now saves**: when the day screen
  disappears (`viewWillDisappear`, as the tab changes), what he composes is committed (`document.commitComposition()`)
  and his page's words are saved at once (`model.saveNow()`, as when he leaves a day, `DayViewController.swift:532`), the
  web's flush on leaving (`leaveSavesPending`, `use-screen-today.ts:15`). So a to-do typed and then Tasks opened is
  sent within that moment. A to-do typed is listed in Tasks at once, from the drawn workspace (stored drafts drawn
  over it), before its save is answered: ruled while building, and the plan's "Decisions made while building" (Task
  3's note (i)) say why.
- **Tasks**: tapped from another tab, the Tasks screen as he left it: the same list, where he scrolled, the hold going
  on. Tapped again while shown: to the top of the list; tapped again at the top, the `Today` list. The web's tab is a
  link to `/tasks`, which always opens `Today` (`navigation.tsx:20`, `tasks.tsx:7-9`) (D2).
- **Calendar** keeps `Not in the app yet` until 1e.2.
- **A row does not take him to its line** (the web's does not); 1d.3a's `openEvent` jump is how it would, if he asks:
  the Tasks screen would select the Today tab and call the day screen's `open(day)` with a pending jump to the row.
- What a tab keeps when he leaves it: the system's, its controller as it was. The Tasks screen works nothing out while
  off screen; when it comes back it works its list out once, if the workspace, today or a hold changed meanwhile.
- **An account change** (the state's owner changes, or signs out and in): the list goes back to `Today` and the top,
  the holds are dropped, an action's answer is not said, the notice is dismissed, and the lists are those of the new
  account's copy.
- **Midnight** (`model.today` moves): the lists are worked out again at once, the day screen's rule; the web waits for
  ten minutes without input (`use-screen-today.ts:44-58`) (D22). A hold goes on to its end.
- A day's page changed from Tasks is an outside change to the day screen, which takes it as it takes any (§10.5, §11.4
  step 5 for a row holding his caret).

### 15.8 Accessibility, sizes, the Mac and iPad

- **VoiceOver's order**: the title; the segmented control (the system reads `Today, 1 of 4, selected`), or at the
  accessibility sizes the list button (`Today`, a pop-up button); then per section its header (`Tue, Dec 1`, a header)
  and per row three elements: the circle (`Mark Buy paint done`, a button, value `not done`); the words, read as one
  element `Buy paint, Due Fri, Repeats every week, Blocked by Fix the bike` (in `Upcoming` `Buy paint, Do, Not today`),
  led by `under Clean the garage, ` when the row has a parent line (my words: the web's `↳` has no spoken form, D12),
  carrying the menu's items as custom actions in the web's order (`Plan today`, `Tomorrow · Fri 11/27`, …, `Pick
  date…`); and `⋯` (`Actions for Buy paint`, the web's label, `tasks-screen.tsx:122`), a pop-up button. The empty row
  reads its sentence; `Loading tasks…` likewise.
- **The largest text sizes**: the words wrap; from the accessibility sizes the tag and its marks go under the words
  (§15.3); the parent line and `Blocked by` stay one line, cut; the circle and `⋯` keep 44 points and sit level with the
  words' first line; a level of the outline is a fixed 20 points (below them, the circle's width); the segmented
  control becomes the list button.
- **Light and dark** are the system's colours; nothing of the row has a colour of its own but the red of a passed tag.
- **iPad and the Mac**: the phone's arrangement, the list at the window's full width inside the list's margins, as the
  day page is drawn there (D11); on a wide window the tag stands far from short words, accepted, as the web's own row at
  its desktop column. The web's desktop layout is the same column beside a sidebar (`.list-screen` changes only its top
  padding, `styles.css:815`); the sidebar is phase 3 (`native-app.md` §10). On the Mac a click on `⋯` opens the menu, a
  secondary click on a row its context menu; there is no swipe and no refresh but the app becoming active.

### 15.9 What is built (1e.1)

- **Web (its own pull request, merged first)**: nothing it shows changes. Out of `tasks-screen.tsx` into a new
  `src/components/task-lists.ts` (no React), which the component then calls: the views and their labels, the empty
  sentences, `upcomingLabel`, the list row's menu (`listRowMenu({ paused, plannedToday, today })`, its groups with each
  item's words and intent), the parent line's rule (`ParentLine`'s blank check), the VoiceOver words (`Mark … done`,
  `Actions for …`), and a composer `taskListSections(workspace, today, view, held)` that calls `getDayView`,
  `getUpcomingByDate`, `taskAncestry`, `asTaskTree`, `taskDateTag`, `deadlinePassed`, `repeatsIn`, `blockedIn` and
  `heldWorkspace` as the components do, so one call gives a case. `getDayView`, `getUpcomingByDate`, `taskAncestry`,
  `asTaskTree` and `heldWorkspace` are already pure `.ts`. `scripts/export-core-fixtures.ts` writes the cases of §15.11,
  with `localeCompare`'s locale fixed to `en-US`.
- **Core**: §15.5's `TodoIndex(…ancestry:)`, `TaskTree`, `TaskLists`, `RowMenu.tasks` and `RowMenu.anotherDayGroup`
  (moved from `DayFacts`), the `localeCompare` order for ASCII; the measurement.
- **Sync**: nothing.
- **UI**, in this order: `ScreenNotice` and the action gate lifted (behaviour unchanged, §15.6); `AppModel.act`'s
  `pageId` optional; the day screen's commit and save on disappearing (§15.7); the cell check (§15.4); the Tasks screen
  (`TasksViewController`: the navigation item, `Loading tasks…`, the list and its data source, the control's section and
  its accessibility-size button, the empty row, pull to refresh, the off-main reading and its numbering, the hold by task
  id and its timer through an injected sleep, the `Blocked by` line kept until a scroll, the menus, swipes and context
  menus, the calendar, the notice); `TaskRowView`; the Tasks tab in `AppTabBarController`, made eagerly, with its
  reselect rule.
- **Two existing tests change**: `native/Tests/AppTabBarTests.swift`'s `a_place_not_built_yet_says_so` (`:52-70`) loops
  over every place after Today; it skips Tasks from now (Calendar and Pages still say `Not in the app yet`), and a new
  test there says the Tasks tab holds the Tasks screen. `native/UITests/DayUITests.swift`'s
  `test_a_place_not_in_the_app_yet_says_so` (`:99-117`) taps `Calendar` in place of `Tasks`. Both change in the commit
  that puts the Tasks screen in its tab.
- **Seed**: a server of its own for the Tasks tests, port 3747 (`native/scripts/ui-test.sh`; 3741 to 3746 are taken), so
  no earlier test's world moves (§15.11).
- **Documents**: every string of §15.10 into `docs/design/native-system.md`, with where it shows, in the task that first
  shows it, and `UIHostingConfiguration` rows among the views built; `docs/plan/native-parity.md`'s Tasks and Upcoming
  rows, and the commands list (`not-today` from Tasks, `plan-task` from Tasks).

### 15.10 Every string 1e.1 shows

The middle dot is U+00B7, the ellipsis U+2026, the em dash U+2014, and `won’t` keeps the web's typographic apostrophe
(U+2019).

| Words | Where | Source |
|---|---|---|
| `Tasks` | the tab (exists) and the screen's large title | `navigation.tsx:20`, `tasks-screen.tsx:44` |
| `Today`, `Upcoming`, `Open`, `Not today` | the segmented control, and the list button's title and menu at the accessibility sizes | `viewLabels`, `tasks-screen.tsx:20` |
| `Nothing planned for today.` | `Today`'s empty row | `tasks-screen.tsx:53` |
| `No open tasks.` | `Open`'s empty row | `tasks-screen.tsx:55` |
| `Nothing set aside.` | `Not today`'s empty row | `tasks-screen.tsx:56` |
| `Nothing planned, starting or due after today.` | `Upcoming`'s empty row | `tasks-screen.tsx:67` |
| `Loading tasks…` | the whole screen with no copy yet | `tasks-screen.tsx:40` |
| `Tue, Dec 1` | an Upcoming date's header | `longLabel`, `tasks-screen.tsx:77` |
| `Do`, `Start`, `Due`, joined by ` · ` | an Upcoming row's label | `kindLabels`, `upcomingLabel`, `tasks-screen.tsx:22-29` |
| ` · Not today` | after an Upcoming row's label, for a to-do set aside | `tasks-screen.tsx:119` (an outlined pill there) |
| `Due today`, `Due Fri`, `Start tomorrow · Due Sun 12/6`, `Was due Mon`, `Unscheduled`, … | a row's tag | `taskDateTag` via `DateTag`, `date-tag.tsx:9`; held by `dates/tags.json` |
| `↳ Clean the garage` | a row's parent line | `ParentLine`, `task-tree.tsx:23` |
| `Blocked by Buy paint`, `Blocked by 2` | a row's line under its words | `blockedByWords`, `blockers-view.ts:16` |
| `repeat` symbol; `Repeats every week` | a row's repeat mark and its spoken name | `RepeatMark`, `repeatMarkName`, `todo-repeat-view.ts:31` |
| `Mark Buy paint done` | the circle's VoiceOver label | `tasks-screen.tsx:115` |
| `Actions for Buy paint` | `⋯`'s VoiceOver label | `tasks-screen.tsx:122` |
| `under Clean the garage` | before a row's words for VoiceOver, with a parent line | my words |
| `Plan today`, `Bring back to today`, `Not today` | the menu's first group | `tasks-screen.tsx:126-127` |
| `Plan today`, `Bring back`, `Not today` | the swipe's first action | the menu's words; `Bring back` is the strip's for the same command (`DayFactsView.swift`, the web's `Not today` row) |
| `Another day`, `Tomorrow · Fri 11/27`, `This weekend · Sat 11/28`, `Next week · Mon 11/30`, `Pick date…` | the menu's second group; `More`'s sheet | `tasks-screen.tsx:130`, `anotherDayItems`, `task-row.tsx:41-50` |
| `More`, `Cancel` | the swipe's second action; the system's sheet | 1c (§11.3) |
| `On today` | after `Plan today`, `Bring back to today`, or today picked | `planOnNotice`, `plan-on.ts:13` |
| `Moved to Sat 11/28` | after a day of `Another day` or a later day picked | `planOnNotice`, `plan-on.ts:13` |
| `Not today — won’t carry over`, then ` · due Fri still tracked` | after `Not today` | `notTodayText`, `row-notices.ts:8-11` |
| `Removed from Thu · still planned for Fri` | after `Not today` when another device planned it elsewhere meanwhile | `rowNoticeText`, `row-notices.ts:29` (the day row's words) |
| `Undo`, `Undone`, `Can't undo · changed since`, `Couldn't undo · your text is kept`, `Not done · your text is kept` | the notice, as on the day page | `rowNotices`, `row-notices.ts:14-20` |

### 15.11 How 1e.1 is checked

- **The Core, against the web** (shared cases, generated by the web's own functions; none exists yet):
  - `tasks/lists.json`: `{ name, workspace, today, view, held, sections: [{ date, title, rows: [{ taskId, words, depth,
    parent, tag, passed, setAside, repeat, blockedBy }] }], empty }` from `taskListSections`, for each view: order
    (document order for `Today`, workspace order for `Open` and `Not today`); a blank and a whitespace title left out; a
    to-do planned later left out of `Open`, one planned yesterday in it, one planned today in it too; one whose only row
    is on a template (unplanned, in `Open`); one set aside in `Not today` and in `Upcoming` with `setAside`, and one set
    aside with a plan row typed on today's page (in `Today`, `setAside` false); two rows of one to-do on today's page
    (once); today's page with an empty trash stamp (live) and one in Trash; a held done to-do still listed; Upcoming
    with do, start and due on one date and on three, a Due two days ahead and three days ahead (the label's order), a
    passed Due with a later plan (red `Do`), equal `createdOn` ordered by id with ids holding `-`, `.`, `:` and capitals
    and the `editor-task:` form, and a `createdOn` that does not parse as a date; a blocked to-do; a repeating one.
  - `tasks/tree.json`: `{ name, workspace, ids, rows: [{ id, depth, outsideParent }] }`: a parent and child both
    listed (no parent line); a child whose parent is not listed and whose grandparent is (nested under the grandparent,
    depth 1, no parent line); a child with no listed ancestor (depth 0, its nearest ancestor as `outsideParent`); a
    parent loop across two pages (`ratchet-b28`'s), broken on the older page; a to-do with rows on two pages (its
    planned day's page wins, then the newest day page, then the first page); a row under a to-do row on the day
    template, and on a database's row template (both walked); a nested row under a line that is no to-do.
  - `tasks/menus.json`: `{ paused, plannedToday, today, groups }` (the list's `paused` prop) for every combination on
    each weekday.
  - `tasks/words.json`: the view labels, the empty sentences, `upcomingLabel` as `[kinds, deadlineOn, today, text]`, the
    VoiceOver words.
  - `tasks/actions/`: `plan-today-from-tasks.json` and `another-day-for-a-to-do-planned-today.json` (today's row stays as
    history), each `{ before, taskId, today, action, receipt, after, notice }` applied by the server's own code with the
    Undo marker in `after`. `plan-task` without `from` is held by `facts-actions/`, `not-today` with `onlyThisDay` by
    `actions/not-today-sets-aside.json` and `not-today-on-a-stale-row.json` (the race's answer).
- **The measurement** of §15.5, against its bar, recorded in the plan.
- **The lift**: the hosted tests named in §15.6 pass with no assertion changed; `ScreenNotice`'s and the gate's own tests.
- **The screen** (hosted, the test server): `Loading tasks…` alone with no copy; each view's rows, words, tags, red tag,
  outline, step and parent line, empty row; the segment shows its list from the top, and the list button at an
  accessibility size; headers not pinned; a tick draws every row of its to-do in the tap's turn and holds them one second
  (an injected sleep), a second tap in it reopens; the hold survives a segment change and a tab change; a held row offers
  no action; a `Blocked by` line that goes keeps its height until a scroll; each menu item sends its command after his
  words are handed over, in each of today's page's three states, says its words and offers `Undo` under §11.5; `Undo`
  brings the row back; a choice after the to-do left the list sends nothing and says `Not done · your text is kept`;
  offline says the same; one action at a time across Tasks and the day screen; a result of an older state is not
  applied over a newer one, and a state with the same workspace brings no reading; an account change goes back to
  `Today`, drops the holds and says nothing of an action out; midnight works the lists out again; leaving the Today tab
  commits and saves; the swipe's and the context menu's items per row; the custom actions; the tab's reselect rule.
- **The typing budget** is run once after the lift and the save on leaving (the day screen's code moved; nothing of a
  keystroke should).
- **On the simulator** (the seeded server on 3747): today's page with `Pack the bag` and nested `Buy sunscreen`, `Call
  the bank` due today, `Take out the bins` repeating; `Fix the bike` unplanned with no dates (`Unscheduled`); `Read a
  chapter` planned yesterday; yesterday's done `Clean the garage` with nested open `Sort the boxes` (the parent line);
  `Water the ferns` set aside with a Due date next week; `Book the flights` planned tomorrow with nested `Choose seats`;
  `Renew the passport` starting in three days, due in five (two rows in `Upcoming`); `Pay the rent` starting tomorrow,
  due the day after (`Do, Due, Start` order); `Paint the fence` blocked by `Buy paint`; forty more unplanned to-dos for
  scrolling. Each test that changes a to-do has its own. Seen: the four lists, light and dark, the largest text size
  (the list button, the tag under the words), landscape if the simulator turns the app; a tick and the second's hold on
  both of `Renew the passport`'s rows; `Plan today`, `Not today`, `Bring back to today`, a day of `Another day`, `Pick
  date…`, each with `Undo`; the swipe and `More`; the context menu. Screenshots in `tests/evidence/native-phase-1e1/`.
- **His data and his device**, by him: the four lists on his phone against the web's phone layout; a scroll of `Open`
  and a tick with no hitch he can see.

### 15.12 What 1e.1 leaves out, recorded

- **The Calendar and a later day without a page**: 1e.2.
- **`Blocked by…` and `Repeat…`** in a Tasks row's menu, and the repeat mark and `Blocked by` line as controls (D16):
  1e.3.
- **Setting a Start or a Due date** (D13): the web's Tasks has no control for it; the web sets dates in the To-dos
  database only (phase 4, `native-app.md` §10).
- **The notice after a tick** (`Done`, `Reopened`, with `Undo`, D4): the tick is queued (1a), its answer may come much
  later, and the engine does not publish an acknowledged tick's operation (`SyncEngine.enqueue` returns a ticket, not
  the operation id). The second's hold and a second tap to reopen are the way back.
- **A tap on a row opening its line** on a day page: the web's row has none; the jump exists (1d.3a) if he asks.
- **Tags tinted in a title** (`TagText`): the app draws no tag on any screen yet (Tags is absent).
- **The held changes' button, the status line and the account menu** on the Tasks screen (D17): they are the day
  screen's; a tick held or unsent from Tasks shows on the Today tab's button and line.
- **Words not saved** reach Tasks with their save's answer, offline only when back (D9).
- **Actions offline** (D21): waited for, like every action (`Not done · your text is kept`); the web draws them ahead.
- **Remembering where each list was scrolled** when he changes segment: each opens at its top.
- **A second to-do of one id** in a list (the web lists both; the app the first).
- **A non-ASCII id's place** among to-dos of one `createdOn` in `Upcoming` (code units, not ICU's order).

### 15.13 The later sub-slices, outlined

**1e.2 The Calendar, and a later day without a page.** Holds: the Calendar tab, the web's `CalendarScreen`
(`calendar-screen.tsx`): the large title `Calendar`; `Earlier` and `Later` (ten days back and on) and `Today` (hidden,
keeping its place, when the first day is today), quiet controls at the top of the list; ten days from the first (today
by default), each a section: its header `Nov 30 · Today · Monday` (`Today`, `Tomorrow`, `Yesterday` when they apply,
`Today` in the tint as the web's `is-today`), which opens that day; the day page's card when the page has written
lines (`pagePreview(page, 2, 160)`: its first two written lines, up to 160 characters; titled with the relative word or
the weekday), which opens the day; then, for today and later days, `getCalendarTasks` (`workspace.ts:1985-1990`: the
day's open plan rows' to-dos, then the to-dos due that day and not planned there), each a read-only square, its words
and its date tag; for a past day, `Task history not shown yet.` or `No page for this day · task history not shown
yet.`. A later day without a page is drawn in the secondary colour; its header asks first, as the web's phone alert does
(`future-day.tsx:44-99`): `Tue, Dec 1 hasn't happened yet` (the web's `longLabel`; the day screen's own empty state says
`Tuesday, Dec 1 hasn't happened yet`, §6: which one the alert says is 1e.2's to settle), `Cancel`, `Create page`
(`ensure-day`, waited for, then the day opened). And on the day screen, the web's `FutureDayState`
(`future-day.tsx:103-134`) under a later day's "… hasn't happened yet": `Planned or due this day` with the same rows
(without a page, only the to-dos due that day), then `Events` and that day's events rows. Needs from 1e.1: the tab's
place in `AppTabBarController`, the off-main reading and its "only when the workspace changed" rule, `ScreenNotice`,
`DateTag`'s words; from 1d.3a, the events rows and the day screen's `open(day)`. Hard parts already seen: **opening a
day from another tab** (select the Today tab, then `dayScreen.open(day)`, with the Today tab's own "back to today" rule
unchanged; what the Calendar keeps when he comes back); **`pagePreview`** has no port and needs a shared case (written
lines, chips, page links, trimming at 160); **a list on the day screen's empty state** (today a
`UIContentUnavailableConfiguration`, which holds no rows: the later day's state becomes a list of its own, its prompt
the first row); **ten days as pages** versus a list that scrolls on (the web pages by ten; the app follows unless he says
otherwise); and `getCalendarTasks` on a past day is not drawn at all (the web says so in words). The Calendar's ten
days read ten pages' documents for the cards: once per state, off the main actor, as Tasks.

**1e.3 `Repeat…` and `Blocked by…`.** Holds: the third group of a Tasks row's menu (`tasks-screen.tsx:131-135`):
`Blocked by…` (`Blocked by 2…` with links; `blockedByLabel`, `blockers.tsx:23`), opening the blocker picker (a
searchable list of open to-dos, `link-tasks` and its removal); `Repeat…` (`Repeat · Every week…` when it repeats;
`repeatMenuLabel`, `todo-repeat-view.ts:26-28`; none for a to-do with no words), opening the repeat editor (the rule's
fields: every N days, weeks or months, weekdays, from the slot or from done, an end; `ruleAfter`, `nextLine`'s `Next
Mon, Dec 7` and `Ends after this one`; `set-todo-repeat`). On both screens the repeat mark and the `Blocked by` line
become the controls they are on the web (the mark opens the editor, `todo-repeat.tsx:27-34`; one blocker's line opens its
line, several a menu of them, `blockers.tsx:49-57`). Needs from 1e.1: the row's menu and the gate. Hard parts: both are
forms (SwiftUI sheets, `native-app.md` §4); the repeat rules' words and `ruleAfter` need shared cases
(`repeats/words.json` holds only the mark's words); the picker's search over to-dos must go through the index, not
`workspace.tasks` per keystroke; `set-todo-repeat` is drawn ahead on the web (`draw-ahead.ts:21`) and waited for in the
app; opening a blocker's line needs the jump, and a line on a document page has nowhere to go (as an events row's,
§14.7). Brian may take 1f before this.

### 15.14 Corrections

The code as built, and the web as it is, win over these documents:

- **§11 (`:654`) and §11.8 (`:888`)**: "setting them comes with Tasks (1e)", "Setting a Start or a Due date … with Tasks
  (1e)". The web's Tasks has no such item (`tasks-screen.tsx:121-136`); dates are set only in the To-dos database
  (`database-block.tsx:656, 738-740`, `database-timeline.tsx:79`). Not in 1e.
- **§2's row for 1e and the brief**: "the three screens"; "the calendar's month and its day cells". Upcoming is a list
  of Tasks (`tasks-screen.tsx:17`); the Calendar is a list of ten days (`calendar-screen.tsx:12`).
- **§6's table**: "The web's lists of what is planned or due that day come with 1e": they are `FutureDayState`'s
  `Planned or due this day` (`future-day.tsx:113`), from `getCalendarTasks`, which without a page holds only the to-dos
  due that day (`tasksOnDay` reads the day's page, `workspace.ts:125-129`). In 1e.2.
- **§9**: "The web keeps a ticked row in place for a second": while its tick is saving and for a second after the
  answer, for a tick made on any screen (`use-day.tsx:809-820`, `task-ticks.ts:8-9, 46-55`). The app holds for a second
  from the tap, Tasks' ticks only (D3).
- **1c's Decisions left "the model building one to-do index per published state and sharing it"** for later; 1e.1 does
  not share it either: Tasks builds its own, with `ancestry`, off the main actor, only while on screen and only when the
  workspace changed, and the day screen's indexes stay as they are (§15.5).
- **"One action at a time" was per screen in the code** (`DayViewController.actionOut`, `:252`) though the documents
  say "for the whole screen" (§12.4): with a second screen it becomes the model's (§15.6).
- **The day screen saved nothing on disappearing** (`viewDidDisappear`, `DayViewController.swift:415-420`; `saveNow`
  only when the drawn day changes, `:532`): with a second tab it commits and saves then (§15.7).
- **`AppModel.act` takes `pageId: String`** (`:711`): for `Not today` with no live page of today it becomes optional.
- **The list context menu is not ruled out for every list**: §11.3's trial ruled it out for rows whose words are a text
  view; a Tasks row has none (§15.6).

### 15.15 Decisions the user may want to overrule

Numbered once and kept; ordered here by how much a person would notice. Each says what the web's phone layout does, what
the app does, and what it costs to change later.

| | The web | The app | Cost to change later |
|---|---|---|---|
| D4 | A tick says `Done` (`Reopened`) with `Undo` | No notice after a tick; the second's hold and a second tap are the way back | The engine publishes an acknowledged entry's operation and receipt; the notice and its `Undo` (the day page's `Task completed` too) |
| D13 | No Start or Due date on Tasks; set in the To-dos database only | None set anywhere in 1e | An item and a date sheet: a feature of the app's own |
| D14 | (1e.2) the Calendar is ten days as a list | The same, not a month grid | A screen of its own |
| D21 | `Plan today`, `Not today`, `Another day` are drawn ahead and work offline | Waited for; offline `Not done · your text is kept` | Drawing ahead and queueing actions, with pages guessed apart from drafts (§11.8) |
| D1 | The four lists are pills in a row | A system segmented control, the list's first row, scrolling with it | One view's place |
| D19 | The pills scroll sideways when they do not fit; same at every width | From the accessibility sizes a pull-down button with the four names; at regular width the control keeps its own width | One branch |
| D6 | The tag is always at the row's end, never wrapping; the title gives way and wraps | The same below the accessibility sizes; from them the tag goes under the words | One branch |
| D15 | The tag is a grey pill with a clock symbol; `Not today` an outlined pill; red text when passed | Words alone, footnote, secondary (red when passed), as the app's strip and page rows | A view per mark |
| D7 | In Upcoming a set-aside to-do has a second, outlined `Not today` pill | ` · Not today` after the label, in the same words' style | One string's shape |
| D16 | The repeat mark opens the repeat editor; `Blocked by` opens the blocker's line or a menu; the menu has `Blocked by…` and `Repeat…` | Marks and words only; the third group absent until 1e.3 | 1e.3 |
| D3 | A ticked row stays while its tick saves and a second after, for a tick made anywhere; its menu still works | One second from the tap, Tasks' ticks only, every row of the to-do; a held row offers no action | Where a timer starts; one guard |
| D5 | `⋯` only | `⋯`, and a trailing swipe (first item, `More`) and the list's context menu | Two providers removed |
| D2 | The Tasks tab always opens `Today` | It keeps its list and scroll; tapped again, to the top, then `Today` | One delegate rule |
| D17 | The save banner and account menu are on every screen | No status line, held button or account menu on Tasks; they are on the Today tab | The day screen's bar items lifted into a shared piece |
| D18 | `Not today` from Tasks sends no `onlyThisDay`: in a race (planned elsewhere meanwhile) it sets aside a to-do planned for Friday | Sends the day row's form with `onlyThisDay: true`: in that race it only takes it off today's page and says `Removed from Thu · still planned for Fri` | A command builder with the parameter, and its notice |
| D24 | With today's page in Trash, `Plan today` makes a fresh today's page | The same, sent with no page to wait for; also while the engine asks for today's page (the outbox's `ensure-day` goes first) | A guard |
| D22 | Today turns over after ten minutes without input | At once, as the day screen | A check of the last input |
| D20 | Upcoming's date headers scroll with the list | The same: not pinned | One flag |
| D23 | A `Blocked by` line that goes keeps its height until he scrolls | The same | One state |
| D9 | The lists show saved words; leaving a page flushes its save | The same: leaving the Today tab commits and saves at once; offline, a typed to-do reaches Tasks when back | The engine publishes stored drafts drawn into the workspace |
| D8 | One tab, one action path | One action at a time for the whole app, held by the model | One gate |
| D10 | A failed action shows the save bar's error | `Not done · your text is kept` | One string |
| D11 | Desktop: the same column beside a sidebar | iPad and the Mac: the phone's arrangement at full width | Phase 3's |
| D12 | `↳` has no spoken form | VoiceOver reads `under <parent>` | One string |

## 16. Slice 1e.2: the Calendar, and a later day without a page

Written 2026-12-05 against the web as it is (`src/routes/calendar.tsx`, `src/components/calendar-screen.tsx`,
`future-day.tsx`, `day-screen.tsx`, `date-tag.tsx`, `event-rows.tsx`, `event-words.ts`, `navigation.tsx`,
`use-screen-today.ts`, `src/router.tsx`, `src/domain/workspace.ts`'s `getCalendarTasks`, `getDayView`, `tasksOnDay`,
`ensureDay`, `src/domain/page-tree.ts`'s `pagePreview`, `src/domain/editor-document.ts`'s `inlineText`, the phone rules
of `src/styles.css`, `tests/v2-pages.test.ts`, `tests/v2-blank-tasks.test.ts`) and the app as built at main after slice
1e.1 (`fee236f8`; `docs/plan/native-phase-1e1.md`'s Corrections, "Cost, measured" and "Decisions made while building"
bind here). Revised the same day after a builder's check against the code (its three blockers ruled by the
coordinator and written in as decided). §15.13 is the outline this replaces. What the outline did not know, read from
the code:

- **Nothing on the Calendar acts on a to-do.** A Calendar row is a square drawn `aria-hidden`, the title and the date
  tag (`calendar-screen.tsx:85-93`): no tick, no menu, no link. The only controls are the day's header, its card, the
  three links at the top, and a later day's prompt. So the Calendar needs no Tasks row, no row action, no notice and
  no gate.
- **A later day without a page holds no plan.** A plan of a to-do for a later day makes that day's page
  (`planOn` calls `ensureDay`, `workspace.ts:579-596, 677-690`; `tests/v2-pages.test.ts:200-211`), so such a day's
  `getCalendarTasks` is only the to-dos due on it (`tasksOnDay` reads the day's page, `workspace.ts:126-138`).
- **`pagePreview` reads a to-do row's words as a written line** (it leaves out only headings and page cards,
  `page-tree.ts:193-197`) and a `[[` link as nothing (`inlineText`, `editor-document.ts:44-53`), unlike an event's
  title, which reads a link as its page's title (§12.2). A page with only to-dos shows them twice: in its card and as
  its rows. That is the web.
- **The web's later-day screen has its events with no label of the rows' own**, under an `Events` heading of its
  section (`future-day.tsx:128-133`: `EventRows` with `page={null}` and `pageEnd={false}`), every event of the day, none
  filtered (there is no page whose `Events` section could hold one).

### 16.1 The cut

None. 1e.2 is one slice of one native pull request, after one web pull request, as 1e.1 was (§16.11 lists nine
native tasks). It is smaller than 1e.1 because the web's Calendar sends nothing but `ensure-day`, which the day screen
already sends: its weight is two readings (the ten days, a page's first lines), one lift (the reading pipeline), one
list, and the day screen's later-day state. 1e.3 (`Repeat…`, `Blocked by…`) stays as §15.13 outlines it.

### 16.2 Goals, non-goals, anti-goals

**Goals.** The Calendar tab shows the web's ten days: each day's header, its page's card when the page has written
lines, and for today and later days the to-dos planned or due that day, each with the web's tag; `Earlier`, `Later` and
`Today` move by ten days. A tap on a day's header or card opens that day. A later day with no page is drawn quiet and
asks before making its page. On the day screen, a later day with no page shows, under "… hasn't happened yet" and its
`Create page`, the to-dos due that day and the day's events, as the web's does.

**Non-goals** (each in §16.12 with its reason): a past day's to-do history (the web says in words that it does not show
it); acting on a Calendar row; events on the Calendar (the web shows none there); a month grid (D14); a Back from a day
to the Calendar; the dot the web's tabs carry for a page with words not saved; anything of 1e.3, 1f or 1g.

**Anti-goals.** The standing ones bind: the server stays the authority and nothing predicted is stored (the Calendar
predicts nothing; `ensure-day` is sent and waited for, as now); one action out at a time for the whole app (the
Calendar starts none; `Create page` is the day screen's, §16.6); every word the web's, held by shared cases where the
web computes it; nothing on a keystroke's path (the Calendar has no typing, works nothing out while off screen, and the
day screen's keystroke path is not touched); no search of `workspace.tasks` or `workspace.pages` per row or per day per
state (every reading goes through `TodoIndex`, built once per state, off the main actor); the main actor never
compares workspaces; no TypeScript, no web view; Apple frameworks only; system components with their default look.
For this slice also: a day's page made by looking at it (the web never makes a page by reading,
`calendar-screen.tsx:16`); a Calendar that freezes while ten days are read on a year of pages; a quiet day that reads
like a missing one (a past day says why it shows no to-dos).

### 16.3 What he sees: the Calendar

**The tab.** The third tab, `Calendar` with `calendar`, as now (`AppTabs.swift:18`). It holds a navigation controller
(`prefersLargeTitles`) whose root is the Calendar screen, `CalendarViewController`, in place of `Not in the app yet`.
The screen is made with the tab bar and kept by it, as `tasksScreen` is (`AppTabBarController.swift:12-31`), so the
reselect rule and the day screen's opening (§16.5) reach it. The loop that makes the other places' stand-ins
(`:33-37`) starts after Calendar; Pages keeps its stand-in.

**The title.** `Calendar`, the system's large title (`navigationItem.title`, `largeTitleDisplayMode = .always`), as the
web's `large-title` (`calendar-screen.tsx:26`), collapsing as he scrolls. The bar holds nothing else.

**With no copy yet** the screen is only `Loading calendar…` (`calendar-screen.tsx:21`), as Tasks' `Loading tasks…`:
`UIContentUnavailableConfiguration.empty()` with that text, the title empty, the list hidden.

**One list.** A plain `UICollectionView` list (`appearance: .plain`, no separators: the web's days have none), the
whole screen scrolling as one, the title collapsing into the bar. Nothing pins. Its sections:

1. **The three controls**, one item: `Earlier`, `Later`, `Today`, in the web's order (`calendar-screen.tsx:28-40`),
   in a row at the list's leading margin. Each is a SwiftUI `Button` in the item's `UIHostingConfiguration`, the
   system's `.bordered` style at its default shape and size, tinted the secondary label colour: the web's quiet pills
   (`.pill`, `styles.css:824`), as the strip's `Bring back` is a bordered system button. `Earlier` carries the
   `arrow.left` symbol before its word, `Later` `arrow.right` after its word (the web's `ArrowLeftIcon`,
   `ArrowRightIcon`), `Today` none. **`Today` is drawn only when the first day shown is not today, and keeps its
   place when it is not drawn** (the web's `invisible`, `:37`): `opacity(0)`, no hit testing, hidden from VoiceOver, so
   `Earlier` and `Later` never move. From the accessibility text sizes, where three do not fit a phone's width, the
   three stand one under another at the leading edge (`ViewThatFits`: the row, else a column); the web's row does not
   wrap. **Marked (D26).**
2. **One section per day**, ten (`DAYS_SHOWN`, `:12`), from the first day shown on, each holding, in order:
   - **The day's header**, an item (not a supplementary header: it is tapped, and an item takes the list's own press
     highlight, §14.3's rule). Its content is the system's `UIListContentConfiguration.header()`, as an Upcoming date's
     header (the web gives both the one rule, `.list-header, .day-header`, `styles.css:831`), its text attributed: the
     month and day (`Dec 5`) in the label colour at the header's own weight; then, when it applies, ` · Today` in the
     tint, ` · Tomorrow` or ` · Yesterday` in the secondary colour, both semibold as the web's are (`.relative`,
     `.is-today`, `:840-841`: the same weight as the date, so nothing differs here); then ` · Saturday`, the weekday in
     full, in the secondary colour at the regular weight (`.weekday`, `:842`). Wraps, never cut. **A later
     day with no page** (`unopened`, `calendar-screen.tsx:55`) is drawn wholly in the secondary colour (the web's
     `--muted`, `styles.css:1205`). No chevron: the web's header is a link with no mark. **Marked (D27).**
   - **The card**, an item, when the day has a live page and that page's preview is not empty (`:75-80`). The system's
     `UIListContentConfiguration.subtitleCell()`: its text the card's title in body semibold (the web's `strong`): the
     relative word when there is one (`Today`, `Tomorrow`, `Yesterday`), else the short weekday (`Mon`), `:77`; its
     secondary text the preview (§16.7), subheadline in the secondary colour (`.note-preview`, `:845`), wrapping with no
     line limit. Its background is the system's `UIBackgroundConfiguration.listCell()` configured with the secondary
     system background colour, the list's horizontal margins as its insets and a 12-point corner radius: the web's grey
     card (`.note-card`, `styles.css:843`, `--radius-block`), drawn with no line around it: the web's card also has a
     1-pixel inset line (`box-shadow: inset 0 0 0 1px var(--line)`), which a system background configuration has no
     part for and which a stroke would restyle. **Marked (D28).**
   - **For a past day**, an item of words in the secondary colour, not tappable: `Task history not shown yet.` when the
     day has a live page, `No page for this day · task history not shown yet.` when it has none (`:81-83`).
   - **For today and later days**, one item per to-do of `getCalendarTasks` (§16.7), nothing when there is none:
     **a read-only row** (§16.4). On an `unopened` day its words are in the secondary colour and its square in the
     quaternary (`.calendar-day.is-future .calendar-task`, `.check-mark`, `styles.css:1206-1207`).

- **Today's mark** is the header's ` · Today` in the tint; nothing else marks today.
- **What a tap does**: on a header or a card, the day opens (§16.5); on an `unopened` header, the prompt (§16.6).
  Nothing else in a day's section is tappable (the web's rows are no links; its past-day words are a `p`).
- **Pull to refresh** asks the server (`UIRefreshControl`, `model.refresh()`), as Tasks. The Mac has no pull.
- **The empty state**: none. Ten days are always shown; a day with nothing shows its header alone, as on the web.

**`Earlier`, `Later`, `Today`.** The screen holds `from: LocalDate?`, nil meaning "today, whatever today is" (the web's
`from={date ?? today}`, `calendar.tsx:15`, with `date` absent). `Earlier` sets the first day ten days back, `Later` ten
days on (`addDays(from, ∓DAYS_SHOWN)`, `:29, 33`), from any first day; `Today` sets it back to nil. Each shows the new
ten from the list's top, without animation (the web opens a new location at its top, `router.tsx:6`). `Earlier` or
`Later` is disabled only where `LocalDate.adding` gives no day.

**What is kept, and the tab tapped again.** Leaving the tab and coming back: the system's, the controller as it was:
the same first day, where he scrolled. Tapped again while shown: to the top (the large title expanded, the Tasks
screen's top rule, `TasksViewController.swift:331-340`, which the first native task moves out of that screen so both
reach it, §16.9); tapped again at the top, the first day back to today.
The web's tab is a link to `/calendar` with no date (`navigation.tsx:21`), which always shows today's ten. **Marked
(D31)**, as D2 is for Tasks.

**Today moving** (`model.today`, the account's midnight): with `from` nil the ten days move with it; with a first day
set they stay, and their relative words, greying and history lines are read again for the new today. At once, as the
day screen; the web waits for ten minutes without input (`use-screen-today.ts:44-69`): D22 applies.

**An account change**: `from` back to nil, the list to the top, the lists of the new account's copy; an open prompt is
dismissed (§16.6).

**Between the first copy and the first reading, and after an account change (the coordinator's ruling: as Tasks).**
The list is hidden until days read under the account the state shows are applied; meanwhile the screen shows the title
alone. An account change also applies an empty list at once (no day of the last account's is held while hidden), as
Tasks applies the lists of an empty workspace (`TasksViewController.swift:402-424`). So he never sees another account's
days, nor ten empty days that are not his. The rule reads the reader's `appliedOwner` (§16.9).

### 16.4 A Calendar row: lighter than a Tasks row

**Decided: not a `TaskRowView`.** The web's Calendar row is not its Tasks row: a square, not a box; no tick, no `⋯`, no
parent line, repeat mark or `Blocked by`; nothing on it is a control (`calendar-screen.tsx:85-93`,
`future-day.tsx:115-121`). A `TaskRowView` with its controls switched off would carry a circle's button, a menu, swipes,
a context menu and custom actions only to turn each off, and a `TasksList` row's identity (`TaskLists.ItemID`'s view and
date) that the Calendar does not have. So the Calendar row is a view of its own, small and with no state:

**`CalendarTaskRowView`** (SwiftUI, `DaythreadUI`), used in two places: in a Calendar list cell through
`UIHostingConfiguration` (as `TaskRowView`, 1e.1 Task 6's form), and in the day screen's strip for a later day
(§16.8), which is SwiftUI already. One line: the `square` symbol at the body size (the web's 18-point `.check-mark`),
then the words (the title as stored, body, wrapping by word and inside a word too long, never cut), then the tag at the
line's end (footnote, the secondary colour, one line, never cut; the system's red when the Due date has passed). **The
square and the tag sit level with the words' first line**, as a Tasks row's circle and tag do (the coordinator's
ruling); the web's `.calendar-task` centres them on a wrapped title (`align-items: center`, `styles.css:846`).
**Marked (D35).** The web's tag is the pill `DateTag` draws (`date-tag.tsx:7-11`): the app draws it as words, as D15
rules for Tasks (D34). At least 44 points tall (the web's 40-pixel `min-height`). No selection, no highlight, no swipe,
no context menu.

**Its inputs, and its look as a value.** The view is drawn from **`CalendarTaskRowLook`**, a second small look type
(`DaythreadUI`, no UIKit, as `TaskRowLook`), made from `(row: CalendarTasks.Row, quiet: Bool, accessibilitySize: Bool)`:

- `quiet`: true for the rows of an `unopened` day on the Calendar (the words in the secondary colour, the square in the
  quaternary: `.calendar-day.is-future .calendar-task`, `.check-mark`, `styles.css:1206-1207`); false everywhere else,
  the day screen's later-day rows included, which the web draws plainly (`.future-day-planned`, `styles.css:1217`, has
  no muted rule). Not quiet: the words in the label colour, the square in the tertiary (the web's `--check`).
- `accessibilitySize`: the caller reads it as `TasksList` does, `preferredContentSizeCategory.isAccessibilityCategory`
  (`TasksList.swift:188, 328`; in the strip, SwiftUI's `dynamicTypeSize.isAccessibilitySize`, the same threshold). It
  gives `tagUnderWords` (D6: from those sizes the tag goes under the words, at their leading edge).
- It answers `wordsInk`, `squareInk`, `tagIsRed` (`row.tag != nil && row.tagPassed`), `tagUnderWords` and `spoken`.

Why a second type and not `TaskRowLook`: `TaskRowLook` is made from a `TaskLists.Row` and carries Tasks' own state
(drawn done, acting, actions enabled, a kept `Blocked by` line, the outline's step); a Calendar row has none of them.
What the two share is the threshold, which is the system's `isAccessibilityCategory` read by each caller (one
expression, not a rule of the app's), and "red when the Due date has passed", which both read from the Core's
`tagPassed` (`deadlinePassed`). Nothing else is common, so nothing is copied.

VoiceOver: one element, `Buy paint, Due Fri` (the words, then the tag; the square is hidden, as the web's
`aria-hidden`), no trait but static text.

### 16.5 Opening a day

**In the Today tab, in place.** A tap on a header or a card selects the Today tab and shows that day on the day
screen, by the day screen's own `open(day)` (`DayViewController.swift:1694-1701`), as an events row's jump does to
another day (§14.7). **The tab bar hands the Calendar two closures** (the coordinator's ruling): `openDay: (LocalDate)
-> Void` and `createPage: (LocalDate) -> Void` (§16.6). `openDay` sets `selectedTab` to the Today tab and calls
`dayScreen.open(day)` (today: `open(nil)`, the screen follows today); a tab set from code does not ask the delegate, so
the Today tab's "back to today" rule (`AppTabBarController.swift:59-71`) does not run for it. What the day screen then
shows is §6's and §16.8's: a page, "No page for …", a page in Trash (today and earlier only, §16.6), today being made,
or a later day.

**It is the day screen's own change of day**, nothing new: `open` sets `shownDate`, forgets the visit's failure
(`failed = nil`) and asks for an update (`DayViewController.swift:1694-1701`); the next draw, `showDay`, finds a new
`drawnDate` and does what it does for any change of day (`:535-546`): the offset to the top, his words on the day he
left saved at once (`saveNow`), that day's notice dismissed, its acting row and the strip's acting to-do cleared (an
action still out is answered and said nowhere). **`open` may be called while the day screen's view is not in a
window** (the Calendar is shown when he taps): it draws nothing then; it only records the day and asks for an update,
which UIKit runs once the Today tab's view is in the window (the selection made in the same turn puts it there), so
the day is drawn as the tab appears. Later, a tap on the Today tab takes him back to today
(`AppTabBarController.swift:65-66`: `shownDate` is set, so `open(nil)`).

The web goes to `/day/$date` (`calendar-screen.tsx:69, 76`), a place of its own whose Back returns to the Calendar.
The app has one day screen (§6) and no Back: the Calendar tab, tapped, is where he left it. **Marked (D30)**; the other
is a second day screen pushed in the Calendar's navigation, which would put two editors of one page on screen.

**What the Calendar keeps**: everything (its first day, its scroll); it works nothing out while the Today tab is shown,
and on its return one reading, if the drawn workspace changed meanwhile (§16.9).

### 16.6 A later day without a page

**Every place the app can reach one, and what each shows:**

| Where | What it shows | What a tap does |
|---|---|---|
| The Calendar, a day after today whose live page (the web's rule, an empty trash stamp is live) is absent | The header quiet (§16.3), no card, the to-dos due that day as quiet rows | The header: the prompt below |
| The day screen, opened from the Calendar, from the day picker (`DayCalendar.picker` reaches every later day, §6), or by the Calendar's prompt | §16.8: "… hasn't happened yet", `Create page`, `Planned or due this day`, the day's events | `Create page`: below |
| An events row (§14.7) | Never one: a row has a tap only when its line is on a live day page | — |
| A move's target (`Tomorrow`, `Another day`, `Pick date…` on the day page, the strip, Tasks) | Never one after the answer: `plan-task` makes the day's page (`planOn` → `ensureDay`) | The move's own notice and `Undo` (§11.5, §15.6); its `Undo` takes back the page the move made, so the day is without a page again |
| The day screen's Next chevron | Never: disabled from today on (§6) | — |
| A later day whose page is in Trash | Both screens: a later day without a page (below). The Calendar quiet, its prompt; the day screen §16.8's state, not "The page for … is in Trash." | `Create page` makes a fresh page (`day:<date>:2`), as the web's `ensureDay` does; the one in Trash stays in Trash |

**A later day whose page is in Trash is a later day without a page (the coordinator's ruling: the web's order).** The
web's day screen tests `isFuture && !page` before its Trash branch (`day-screen.tsx:51` against `:79-86`), so a day
after today with no live page shows `FutureDayState` whether or not a page of it is in Trash; the app showed the Trash
state there (§6's table). Now:

- **`DayContent.content(for:today:in:)`** (`DayContent.swift:16-22`) checks "after today" before Trash: a live page is
  `.page`; else a day after today is `.notYet`; else a page in Trash is `.inTrash`; else today `.askingForToday`, an
  earlier day `.noPage`. Today and earlier days keep the Trash state as built. If wrong: one branch's order.
- **What pins it**: no shared fixture pins `DayContent` today (`day-page/cases.json` pins only `Workspace.dayPage` and
  `trashedDayPage`, `DaysTests.swift:10-20`); the hosted `native/Tests/DayContentTests.swift` does. It gains
  `a_later_day_whose_page_is_in_trash_has_not_happened` (a page of tomorrow with a trash stamp: `.notYet`) beside
  `a_day_whose_page_is_in_trash_says_so` (yesterday, unchanged) and the today case (unchanged). And the web's order
  becomes a shared case: the web pull request moves `DayScreen`'s branch choice into a pure
  `dayScreenState(workspace, date, today)` (`'page' | 'future' | 'trash' | 'make'`, a new `src/components/day-state.ts`,
  which `day-screen.tsx` then calls; nothing it shows changes), and the script writes `day-page/states.json` (`{ name,
  workspace, date, today, state }`: a live page, none later, none earlier, none today, a page in Trash earlier, today
  and **later** (`future`), a later page in Trash with a new live one (`page`)). `DayContentTests` gains
  `the_days_state_is_the_webs`, mapping `make` to `.askingForToday` for today and `.noPage` for an earlier day (§6's
  recorded difference: the app does not make a past page by opening it).
- **Every caller of `DayContent.content`**: the day screen's `showDay` (`DayViewController.swift:506`) is the one that
  changes what it draws. `TasksViewController.pageNamed` (`TasksViewController+Actions.swift:137`) takes only `.page`,
  and `.inTrash` and `.notYet` both name no page: unchanged. The day screen's other four calls
  (`DayViewController.swift:1293, 1311, 1640, 1890`) ask about today, which is never after today: unchanged. The strip
  does not call it (`DayFacts.of` has its own rule, `.none` for a later day without a live page) and
  `updateStripEnabled` compares with `.askingForToday` only: unchanged.
- **What it costs**: a later day's page in Trash has no `Restore` on the day screen any more, as on the web (whose
  only way back is its Trash view, which the app does not have: parity's Trash row). A draft the engine keeps for such a
  page stays in the "Not saved" menu as now; the day shows the later-day state, not that draft's status line
  (`native-system.md`'s "A day whose page is in Trash shows its empty state" now reads "today or an earlier day").

**The prompt** (the web's phone form, `FutureDayPrompt`, `future-day.tsx:44-87`: an `AlertDialog` below 600 pixels, a
popover above): the system's alert, `UIAlertController` with `.alert` style, presented by the Calendar screen.

- **Title**: `Tuesday, Dec 1 hasn't happened yet`: the day screen's own sentence for the same day (`DayTitle.text`,
  `DayViewController.swift:1727`), so one sentence names one state wherever it shows. The web's is `Tue, Dec 1 hasn't
  happened yet` (`longLabel`, `future-day.tsx:49`). No message. **The mix of languages is intended**: `DayTitle.text`
  words the day in the reader's language (`Locale.current`, `DayTitle.swift:7-10`), as the day screen's title and
  sentences have since phase 0, while the Calendar's own words (its headers, cards, tags) are the web's `en-US`, written
  out in the Core, as Tasks' are. The alert repeats the day screen's sentence, so it is in the day screen's language;
  on an English device the two agree. **Marked (D29).**
- **Buttons**: `Cancel` (`.cancel`) and `Create page` (`.default`, the alert's `preferredAction`, the web's primary,
  `:63-68`). `Cancel` writes nothing (the web's R6). **A tap outside does not dismiss a system alert**; the web's dialog
  closes on a tap on its backdrop (`isDismissable`, `future-day.tsx:76`). Only `Cancel` closes it here. **Marked (in
  D29).**
- **`Create page`** (the coordinator's ruling) calls the tab bar's `createPage(day)`, which selects the Today tab,
  calls `dayScreen.open(day)`, then `dayScreen.createPage(on: day)`, a new internal entry of the day screen. It reaches
  the **same code path** as the day screen's own `Create page` (`DayViewController.act(.create, on:)`, `:1759-1779`).
  `createPage(on:)` decides from `DayContent.content(for: day, today: model.today, in: model.workspace)` **computed
  then**, not from `content` (what was drawn last, which is still the day he was on until the next draw): only for
  `.notYet`, and while `running == nil`, it calls `act(.create, on: day)`; for anything else (a page made meanwhile
  elsewhere, a day that became today at midnight and is being asked for, no copy) it sends nothing and the day is only
  opened. The web makes the page first and opens the day only on success (`:50-55`), its dialog pending meanwhile; a
  system alert cannot hold a pending button (its buttons dismiss it). **Marked (D32).**
- **Step by step, as built from there on**: `act` sets `running` (the attempt: the day and `.create`), clears `failed`,
  asks for an update, and starts `model.perform(Command.ensureDay(day), owner:)` under the account shown at the tap.
  The day screen, appearing as the tab changes, draws the day (§16.5): the later-day state with `Create page` showing
  the system's activity indicator and every empty-state button disabled (`running != nil`, `:1739-1754`), its
  `Planned or due this day` rows and events rows drawn as usual. **Applied**: `perform` returns once the copy holds the
  reply, `running` is cleared, and the state holding the new page draws it (`.page`, edited as any page). **Not
  applied** (no connection, a failure, a refusal): `failed` is the attempt, and the state's second line reads
  `Couldn't create a page · try again`, the button enabled again. **He left meanwhile**: if he moved to another day,
  `open` cleared `failed` and nothing is said there; if he left the Today tab, the answer is recorded and the line shows
  when he comes back to that day (a state, not a notice: it holds no slot).
- **The command**, as built: `{ "type": "ensure-day", "date": "<the day>" }` (`Command.ensureDay`), sent with
  `model.perform(command, owner:)`, waited for, not through the outbox, naming no page not to overtake (it writes a new
  page). The server answers `Day opened` with the page's id (`workspace.ts:1065-1068`), the page from the day template
  (`ensureDay`, `:677-690`), in the state that holds it, which the day screen then draws.
- **Refusals and failures**, as built: no connection, a failure, or a refusal (`Page id already in use`, a date the
  server does not read) say `Couldn't create a page · try again` as the state's second line, and the button works again.
  These are the empty state's own words (§6), not a notice: the ruling "every refusal on a send's path says `Not done ·
  your text is kept`" is for actions that carry his words; `ensure-day` carries none.
- **Undo**: none. The web's `Create page` gives no notice and no Undo (`useCreateDay`, `:13-26`); the app's neither.
  The page made ends the server's Undo slot like any write: a notice still offering `Undo` loses it by §11.5's rule.
- **The account changed** between the alert and the tap: nothing is sent and nothing said (the owner the alert was made
  under is checked at the tap, 1e.1's ruling for a sheet). An account change dismisses an alert still shown.
- **Not gated by `beginAction`**: the day screen's empty-state buttons never were (`act` checks only `running`); a
  `Create page` while a row action is out elsewhere is sent. Kept as built (Corrections).

### 16.7 The readings

All worked out from `model.workspace` (the drawn copy, stored drafts drawn over it: a line typed on a later day's page
is in that day's card at once, 1e.1's ruling) and a `TodoIndex` of it, off the main actor, by the lifted pipeline
(§16.9). `today` is `model.today`.

**The ten days** (`calendar-screen.tsx:22-46`): `from` (nil: today), then the next nine. For each day:

- **Its live page**: the web's rule (`:42`: type `daily`, that date, `trashedAt` falsy), which is the index's
  `dayPageId(on:)` (`TodoIndex.swift:312-314`, recorded by the walk with `ancestry`).
- **`unopened`**: the day is after today and has no live page.
- **The header's words**: the month and day (`Dec 5`, `en-US` `{ month: 'short', day: 'numeric' }`), the relative word
  (`Today`, `Tomorrow`, `Yesterday` against today), the weekday in full (`Saturday`) (`:52-54`).
- **The card**: when the page is live and `pagePreview(page, 2, 160)` is not empty (`:75, 100-102`): its title the
  relative word, else the short weekday (`weekday`, `dates.ts:29-31`: `Mon`); its words the preview.
- **`pagePreview`** (`page-tree.ts:193-197`): the page's blocks flattened depth first (a block, then the blocks nested
  under it), leaving out headings and page cards; each block's words as `inlineText` reads them with the page's date
  (a `@date` chip as its stored text without the year when it is the page's, `@Nov 20 3pm`; a `[[` link as nothing; a
  link's own words), trimmed and every run of JavaScript's `\s` made one space; empty ones left out; the first two,
  joined by ` · `; when the result is longer than 160 UTF-16 code units, its first 159 and `…`. A document that does not
  parse reads as no blocks (`pageNodes`). **One difference, recorded**: where unit 159 splits a surrogate pair the web
  keeps half of it (drawn as a replacement mark); the app drops that half, so its preview is one unit shorter there.
- **For a past day**: the history words, by whether it has a live page.
- **For today and later days, `getCalendarTasks`** (`workspace.ts:1985-1990`): first the day's plan rows' to-dos, in
  the page's document order (a nested row right after its parent), each once (its first plan row), the first to-do of
  the workspace with that id, open and not blank (`tasksOnDay` and `getDayView().planned`, `:126-138, 1952-1983`;
  `paused` is not tested); then every to-do, in the workspace's order, open, not blank, whose Due date is that day and
  that is not among the first part. With no live page, the second part only. Each row: the words as stored; the tag
  `DateTag.text(for: task, today: today, pageDate: today, planned: index.plannedOn(id))` and `passed`
  (`deadlinePassed`), the web's `DateTag` with its `pageDate` left as `today` (`date-tag.tsx:7-9`), exactly a Tasks
  row's tag. A second to-do of one id: the first only, by code units (1e.1's rule; the web lists both).

**What the Core gains** (`DaythreadCore`, Foundation only, every value equatable and `Sendable`):

- `DayWords.monthDay(_:)` made public (`Dec 5`) and `DayWords.fullWeekday(_:)` (`Saturday`), `en-US` written out.
- `PagePreview.of(_ page: Page, lines: Int = 2, max: Int = 120) -> String`: `pagePreview`, over `Document.blocks`,
  `InlineText.plain` and `InlineText.collapsingJavaScriptSpace` (which collapses then trims: the same result as the
  web's trim then collapse), counted and cut in UTF-16.
- `TodoIndex`: **`due(on day: LocalDate) -> [String]`**, the to-do ids whose Due date is that day, the first to-do of
  each id, in the workspace's order, whatever their status, recorded in the loop over `workspace.tasks` the index
  already makes (`TodoIndex.swift:73-76`), so with or without `ancestry` (status and blank are read from `task(_:)` by
  the reading); and **`dayPagePosition(on:) -> Int?`**, the place in `workspace.pages` of `dayPageId(on:)`'s page,
  recorded beside it (ancestry only), so the reading takes the page without a search. Nothing else changes in the walk.
- `CalendarTasks.rows(on day:, in workspace:, index:, today:) -> [CalendarTasks.Row]` (`taskId`, `words`, `tag:
  String?`, `tagPassed`, and its spoken words): `getCalendarTasks` with each row's tag, from the index alone. Its first
  part needs `index.hasAncestry` (`planRows(onPage:)`); without it, only the second part (the day screen's later day,
  which has no live page by its own rule, §16.8).
- `CalendarDays.of(from:, today:, in workspace:, index:) -> CalendarDays`: ten `Day`s, each `date`, `monthDay`,
  `relative` (`today`, `tomorrow`, `yesterday` or nil), `weekday`, `unopened`, `card: Card?` (`title`, `preview`),
  `history: String?` (past days), `rows: [CalendarTasks.Row]`, and the header's spoken words (§16.10). Strings, dates
  and ids only. `CalendarDays.loading` is `Loading calendar…`; `daysShown` is 10.
- `EventRows.of(blocks:pageId:day:index:)`'s `pageId` becomes `String?`: nil is the web's `page={null}` (no line is
  "here", no section is the page's own, the anchor is before the first line and labelled). For §16.8.

**What each costs, against 1e.1's figures** (Debug, the iPhone 17 simulator, an M4, the Tasks fixture of Task 8:
3,010 to-dos, 300 day pages, a year of drafts; the index reusing the last with ancestry read 76 to 82 ms, Release
12.6):

| Reading | What 1e.2 adds | Bar (Debug, median) |
|---|---|---|
| The day screen's state drawn (`TypingFeelTests`' strip index, the first state drawn) | `due(on:)`: one dictionary append per to-do with a Due date, in a loop the index already makes; on a later day without a page, `CalendarTasks.rows` (a few dictionary reads) and its events rows | unchanged within the runs' spread |
| The Tasks reading (`test_the_tasks_reading_on_a_large_workspace`) | the same append | unchanged within the spread; `Upcoming`'s accepted miss (163 to 173) not made worse |
| **The Calendar's reading**, off the main actor: the index with ancestry reusing the last, then `CalendarDays.of` | at most ten parses of a day page's document for the previews, ten lookups of plan rows and due ids, a tag per row | at most 150 ms (Tasks' bar). The fixture's tomorrow holds 2,910 to-dos due (1e.1's Task 8): measured on it and on its `spreadingDueDates` variant, both stated |
| The Calendar's state on the main actor: a new reading applied when its rows are the same (one row's tag changed) | the list's in-place reconfigure (§16.9) | at most 16 ms |
| The same when the rows listed change (a to-do due tomorrow ticked) | the snapshot path | stated; 1e.1 accepted 34 to 40 ms for Tasks at this size, and the same ruling is asked for here if missed |
| The Calendar's first layout | ten headers, a card or two, the first screen of rows | at most 100 ms |

Measured after the list is built and before the screen is (1e.1's order: §16.11 task 5). If a bar is missed the plan
stops there and reports; the remedies in order: keep the previews between readings by document text (as the index
keeps drafts, `sameText`); keep each page's part of the index between states (1d.1's named remedy, deferred by 1e.1).

**Shared cases that do not exist yet** (made by `scripts/export-core-fixtures.ts`, fixed time zone, `en-US`):

- `calendar/days.json`: `{ name, workspace, from, today, days: [{ date, monthDay, relative, weekday, unopened, card:
  { title, preview } | null, history, rows: [{ taskId, words, tag, passed }] }] }` from a composer `calendarDays`.
  Cases: from today; from ten days back (past days, with and without a page: both history sentences) and ten on; a later
  day with no page and a to-do due on it (unopened, its row); a later day whose page is in Trash (unopened); a page with
  an empty trash stamp (live); today with plan rows nested and twice, a done one, a blank and a whitespace title, a set
  aside one (listed), then due ones in workspace order, one already planned there (once), one done (left out); a to-do
  due on a day it is planned on another day (in the second part); a passed Due (`passed`); a page with headings only
  (no card); a page whose only written lines are to-dos (its card shows them); yesterday, today and tomorrow's words;
  a year boundary (from Dec 28).
- `calendar/preview.json`: `{ name, page, lines, max, preview }` from `pagePreview`: headings and a page card left out;
  a to-do row's words counted; a bullet nested under a paragraph (depth first); a `[[` link (nothing); a chip of the
  page's year and of another; a link's words; runs of spaces, tabs and a no-break space; an empty and a whitespace
  line; three written lines (two kept); exactly 160 units (not cut) and 161 (cut to 159 and `…`); a surrogate pair
  split at 159 (the app's answer stated beside the web's: the recorded difference); a document that does not parse.
- `calendar/words.json`: `DAYS_SHOWN`, `Loading calendar…`, the two history sentences, the card titles by weekday and
  relative word, the header's parts for each weekday.
- `events/rows.json` gains the web's later-day rows in its existing shape, `{ name, workspace, pageId, day, anchor, rows
  }`, as the case `a-later-day-without-a-page`: `pageId` is `null` (the key kept, its value null: the web's
  `page={null}`); `rows` every event of the day (`dayEvents`, none filtered: `rowsFor` needs a page and is not applied)
  with `backLabel(workspace, null, line)` (`event-words.ts:75-81`, never `in …` or `on this page`); `anchor` is
  `{ "afterId": null, "labelled": true }`, the web's `eventsAnchor([], …)` (no heading, `broughtInsertIndex` 0): the
  app's label row stands for the web's section heading there (D33). The Swift test reads a null `pageId` as nil.

**What becomes pure on the web** (its own pull request, merged first; nothing it shows changes): out of
`calendar-screen.tsx`, into a new `src/components/calendar-days.ts` (no React), which the component then calls:
`DAYS_SHOWN`; the header's words (`monthDay`, the relative word, `fullWeekday`, written inline at `:52-54` with
`toLocaleDateString`); the card's title rule (`:77`) and `preview` (`:100-102`); the history sentences (`:83`, inline
JSX); the loading words (`:21`); and a composer `calendarDays(workspace, from, today)` that calls `getCalendarTasks`,
`pagePreview`, `taskDateTag`, `deadlinePassed` and `plannedOn` as the screen does, so one call gives a case.
`getCalendarTasks`, `pagePreview`, `taskDateTag`, `deadlinePassed`, `plannedOn` and `backLabel` are pure `.ts` already.
`future-day.tsx`'s `Planned or due this day` is a constant the app copies with its source (no case needed). And out of
`day-screen.tsx`, into `src/components/day-state.ts`, the branch choice `dayScreenState` (§16.6,
`day-page/states.json`).

### 16.8 The day screen's later day

Today (`DayContent.notYet`) the day screen shows the system's content-unavailable configuration as the list's
background, under the header, with an empty page and no guests (`DayViewController.swift:517-534`). The web's
`FutureDayState` (`future-day.tsx:103-134`, `day-screen.tsx:51-59`) shows, in its place: the sentence and `Create page`
in a dashed box, then inside it `Planned or due this day` and the rows, then outside it an `Events` section with the
day's events rows. The app keeps the order and builds each part from what the screen already has:

1. **The prompt**: the same `UIContentUnavailableConfiguration` as now (`emptyState(for:on:)`, `:1716-1756`,
   unchanged: the sentence, `Create page`, its activity indicator, its failure line), drawn by a second
   `UIContentUnavailableView` held in the header, shown for `.notYet` only; for `.notYet` the list's background is
   nil. The other three states (`.noPage`, `.inTrash`, today being made) keep the background as now. Moved because the
   rows below must follow it, and a background is covered by rows. `emptyState` stays the configuration it is, so what
   tests read of it does not change. **Its place in the header**: `DayHeaderView.hold(prompt:)` **inserts** the view
   directly after the title's stack (`outer.insertArrangedSubview(view, at: 1)`), not appended: `hold(facts:)` appends
   (`DayHeaderView.swift:96-99`) and is called first (`DayViewController.swift:360`), so an appended prompt would land
   after the strip. The header's order is then: the title's stack (with the status line), the prompt, the strip.
   Hidden, the prompt takes no room (an arranged subview), and a change of its visibility or configuration calls
   `stripHeightChanged()` (`:871-875`), the one path that lays the header out again.
2. **`Planned or due this day`**, a part of the strip (`DayFactsView`), after the prompt, only when the day has rows
   (`tasks.length > 0`, `:111`): a `GroupBox` titled as `Due soon` is (the same label look: capitals, footnote
   semibold, the secondary colour), its rows `CalendarTaskRowView`s (§16.4) with `quiet: false`. Its rows are
   `CalendarTasks.rows(on: day, …)` with the screen's own index (no ancestry: by the screen's rule the day has no live
   page, so the to-dos due that day), held in `DayFactsModel.laterDay: [CalendarTasks.Row]`, set through a `show` of its
   own when a state is drawn (only when it differs, as `show(_ facts:)`), empty on every other day. `DayFacts` itself
   does not change (`.none` for a later day without a page, the web's `dayFacts`, `day-facts.ts:24-25`), nor do its
   shared cases. **What must count for the strip's visibility**: `DayFactsModel.isEmpty` becomes `facts.isEmpty &&
   line == nil && laterDay.isEmpty`, so `updateStripHidden` (`DayViewController.swift:862-867`) shows the strip for a
   later day with rows and hides it with none; the setter's draw ends, as every draw does, in `updateStripHidden`.
3. **The events rows**: the page's guest rows on the empty page the screen already draws: every event of the day, led
   by the quiet `Events` label row (the web's section heading `<h2>Events</h2>`), each row's time, title and place
   (`backLabel` with no page: `Thu, Oct 22 · Notes`, `Trip notes`; never `in …` or `on this page`). Four changes, each
   against the code:
   - `DayGuests.EventSource.pageId` (`DayGuests.swift:65`) becomes `String?`, its `==` comparing two nils as equal and
     a nil with an id as different; `EventRows.of(blocks:pageId:day:index:)`'s `pageId` becomes `String?` (§16.7).
   - `composeGuests(on:of:in:)` (`DayViewController.swift:697-724`) is reached only from `edit(_:in:)` for a live page
     and guards on `workspace.page(pageId)`: it stays as it is. A new `composeLaterDayGuests(on day:, in workspace:)`
     builds `EventSource(workspace:, index: todoIndex(of: workspace), pageId: nil, day:)`, sets `eventsIndex` to its
     index, and returns `dayGuests.compose(dayGuests.place(on: "[]", view: nil, events:, today: model.today), view:
     nil, preparing: false, answer: .everything).handed`, as `composeGuests` does for another day.
   - `showDay`'s branch for a day with no live page (`:517-528`) calls it for `.notYet` only: `document.show(page:
     emptyPage, in:, index:, guests: composed.guests)`, `handed = composed`, and **does not clear `eventsIndex`** there
     (it is cleared, as now, for `.noPage`, `.inTrash` and `.askingForToday`, which hand no guests).
   - A tap on such a row is `openEvent` (`:757-775`), unchanged, which reads `eventsIndex`: the event is read again by
     its id; its line is never on this day (the day has no page), so a row with a tap is one whose line is on another
     live day page, and the tap opens that day in place with the jump pending (§14.7), `Couldn't find that line` when it
     is gone. A row whose line is on a document page has no tap, as on any day.
   The guests are placed when a state is drawn (`DayGuests.place` keys its placing by the words, here `[]`); nothing is
   placed on a key.

The strip's other parts are absent on such a day (as now), and the header's height follows the prompt and the strip
as it follows the strip today. **Marked (D33)**: the web's box, its centred heading and its `Events` heading.

**Checked first** (the first step of the task that builds it, on the simulator): a `UIContentUnavailableView` in the
header's stack sizes to its content at the default and the largest text size, its button and failure line included,
and the header lays out again when its configuration changes. Fallback, if it does not: the prompt stays the list's
background, and the background's top is placed under the strip's last part rather than under the title (one inset),
with the events rows' anchor after it.

### 16.9 What is reused from 1e.1, and what is lifted

- **Reused as it is**: the tab bar's eager screen and its reselect delegate rule (`AppTabBarController`); `DateTag`,
  `deadlinePassed`, `TodoIndex` with `ancestry`, `dayPageId(on:)`, `planRows(onPage:)`; the system's
  `isAccessibilityCategory` threshold, read as `TasksList` reads it (§16.4: the row's look is a second small type, not
  `TaskRowLook`); `Loading …` as the screen's content-unavailable configuration; `UIHostingConfiguration` rows (Task 6's
  form); the day screen's `open(day)`, `act(.create, on:)`, `EventRows`, `DayGuests`, `openEvent`; `model.refresh()`.
- **Not used**: `ScreenNotice`, `beginAction`/`endAction`, `TasksList`, `TaskRowView`, `TaskLists`, `RowMenu`: the
  Calendar has no action and no notice.
- **Moved, in the first native task with the lift**: the Tasks screen's top rule, `topInset` and `toTop(animated:)`
  (`TasksViewController.swift:331-340`, private), into an internal extension of `UIViewController` in a file of its own
  (`LargeTitleTop.swift`): `func largeTitleTop(of scrollView: UIScrollView) -> CGFloat` (the inset as it is plus what
  the navigation bar would grow by, read now and remembered nowhere, exactly the body of `topInset`) and `func
  scrollToLargeTitleTop(_ scrollView: UIScrollView, animated: Bool)`. `TasksViewController` keeps `topInset` and
  `toTop` as private one-line forwards, so `reselected()`, `select(_:)` and `accountChanged()` read as before and
  Tasks' tests (`the_tasks_tab_tapped_again_goes_to_the_top_then_today`,
  `a_top_learned_in_portrait_is_not_the_top_in_landscape`, `nothing_of_a_refreshs_inset_is_remembered`) do not change.

**Lifted, behaviour unchanged (the first native task): the reading pipeline**, named **`OffMainReader<Asked, Lists>`**
(internal, `DaythreadUI`, its own file; not `ListReader`, which reads as `ListReading`, the day page's reading,
`ListReading.swift:8`). Both screens own one. Its interface, in full:

```swift
@MainActor
final class OffMainReader<Asked: Equatable & Sendable, Lists: Sendable> {
  /// The state `model.workspace` is of: equal values mean the same drawn workspace. Never holds a workspace.
  struct ReadAt: Equatable, Sendable { let published: Int; let replayed: [Int] }
  /// What a reading reads; compared only off the main actor.
  struct ReadFrom: Equatable, Sendable { let workspace: Workspace; let asked: Asked; let today: LocalDate }
  /// What the shown lists were read from, the state that was (moved on by an unchanged reading), and their index.
  struct Shown { let from: ReadFrom; let readAt: ReadAt; let index: TodoIndex }
  /// Builds the index (reusing `previous`) and the lists, off the main actor.
  typealias Read = @Sendable (ReadFrom, _ previous: TodoIndex?) async -> (TodoIndex, Lists)

  init(
    model: AppModel, read: @escaping Read,
    applied: @escaping @MainActor (_ lists: Lists, _ owner: String?) -> Void,
    needsUpdate: @escaping @MainActor () -> Void)

  private(set) var inWindow: Bool                 // false until `appeared()`
  private(set) var shown: Shown?
  private(set) var appliedOwner: String?          // the account of the lists last applied; nil before and after a reset
  private(set) var readingsStarted: Int
  private(set) var readingsApplied: Int
  private(set) var updatesOffWindow: Int
  var readAtNow: ReadAt { get }                    // `model.state.published`, `model.replayedRecords`

  func appeared()                                  // inWindow = true
  func disappeared()                               // inWindow = false
  /// The screen's `updateProperties` calls this first: false off its window (and counts `updatesOffWindow`),
  /// reading nothing of the model, exactly as `TasksViewController.swift:202-205` does now.
  func admitsUpdate() -> Bool
  /// Asks for a reading of what is drawn now when (state, today, asked, owner) differ from the last asked; one reading
  /// in flight, one waiting ask; nothing without a workspace or off the window (asked again later).
  func ask(_ asked: Asked)
  /// The reader's part of an account change: forgets the last ask, the lent index, `shown` and `appliedOwner`.
  func accountChanged()
}
```

- **What the reader owns**: the ask key (its `ReadAt`, today, the screen's `Asked`, the owner: `model.state.workspace
  == nil ? nil : model.state.owner`), compared on the main actor and holding no workspace; single flight (`readingOut`,
  `askWaiting`); the step off the main actor (`work`: `from == shown?.from` gives `.unchanged`, else `read`);
  `lastIndex` by owner, lent only within an owner; the return's checks (`TasksViewController.swift:265-285`: a waiting
  ask starts with the index just built and this result is dropped; a result under an owner the state no longer shows
  forgets the last ask and calls `needsUpdate()`); `shown`; `appliedOwner`; the window gate and `updatesOffWindow`; the
  counters.
- **How a result reaches the screen**: an `.unchanged` reading is **not** reported: the reader moves `shown` to the new
  from and state (keeping its index), as `:280-285` does. A read one is recorded first (`shown`, `appliedOwner`,
  `readingsApplied += 1`), then reported once through `applied(lists, owner)`, on the main actor in the same turn. The
  screen unhides its list in `applied` (Tasks: `:300`), after its own work (Tasks: the kept `Blocked by` lines and
  `list.apply`, `:286-296`).
- **What each screen keeps**: Tasks its hold, `keptBlocked`, segments, `drawnOwner` (the account last drawn, which is
  how it sees an account change), the hiding rule (`collectionView.isHidden = reader.appliedOwner == nil ||
  reader.appliedOwner != owner`), its notice, and `still`/`stillLists`, which read `reader.shown`, `reader.appliedOwner`
  and `reader.readAtNow` (`TasksViewController+Actions.swift:191-213`); the Calendar its `from` (its `Asked` is the
  first day shown, `from ?? today`), its list and the same hiding rule.
- **The account reset**: the screen's `accountChanged()` (Tasks: `:402-424`) does its own part (holds, `keptBlocked`,
  `selectedView`, the empty list applied, the notice) and calls `reader.accountChanged()` for the reader's part
  (`lastIndex`, `shown`, `lastAsked`, `appliedOwner`). The screen calls it; the reader never calls the screen's.
- **Tasks' members the tests read stay, with the same names and types, as forwards**: `inWindow`, `readingsStarted`,
  `readingsApplied`, `updatesOffWindow`, `readAtNow`, `appliedOwner`, and `shown` as the same tuple
  `(from: ReadFrom, readAt: ReadAt, index: TodoIndex)?`, where `TasksViewController.ReadAt` is a typealias of the
  reader's and `TasksViewController.ReadFrom` keeps its fields (`workspace`, `view`, `today`, `held`), made from the
  reader's (`Asked` for Tasks is `struct { view; held: Set<String> }`). The five-argument `TasksViewController.Read`
  typealias and `readOffMain(_:_:_:_:_:)` stay as they are (`:16-25`, read by `TasksFixtures.swift:190-198`); the screen
  adapts its `read` to the reader's two-argument one inside. **The test sources stay byte for byte**: the four suites
  that read these members, `TasksScreenTests` (21 tests), `TasksActionTests` (34), `TasksListTests` (27, where it
  reads the screen) and `DraftAskTests` (30; `:595` reads `tasks.screen.inWindow`), and `TasksFixtures.swift`, are not
  edited; their counts are recorded before and after, and the whole app suite's (655 in 49 at `33e20819`).
- **Proved**: those four suites unchanged and passing; then `OffMainReader`'s own tests: an older reading never applied
  over a newer; a state with the same workspace reads nothing and reports nothing; off its window nothing, one reading
  on return; a reading back under another owner asks again; the index lent only within an owner; `accountChanged()`
  forgets `shown` and `appliedOwner`. Why lift rather than copy: the pipeline is the part 1e.1 got wrong twice (the
  workspace compare on the main actor, then `still`'s), and a copy would carry its fixes in two places.
- **Not lifted, written for the Calendar**: the list's in-place apply. `CalendarList.apply` follows `TasksList.apply`'s
  rule (`TasksList.swift:79-138`: the same items in the same places reconfigure the changed ones on the shown
  snapshot, and a new today redraws every header; otherwise one new snapshot): twenty lines over item kinds the
  Calendar has and Tasks has not (header, card, history, row), so a generic over both would cost more than it saves.

`CalendarList`'s items: `.controls`; per day `.header(date)`, `.card(date)`, `.history(date)`, `.row(date, taskId)`
(a struct whose task id compares by code units, as `TaskLists.ItemID`). Sections: `.controls`, `.day(date)`. Only a
header and a card highlight and select (selection reported and taken away at once, animated, 1d.3a's rule); a tap's
day is read from the item, its kind (open or prompt) from the lists shown.

### 16.10 Accessibility, sizes, the Mac and iPad

- **VoiceOver's order**: the title; `Earlier`, `Later`, `Today` (buttons; `Today` absent while not drawn); then per day
  its header, a heading and a button, `Dec 5, Today, Saturday` (the web's section label is `Dec 5, Saturday`,
  `calendar-screen.tsx:64`; the app reads the relative word too, the dots as pauses: my words), with no word added for
  an `unopened` day (the alert says it); the card, a button, `Today, Wrote the plan · Called Lu` (its title, then its
  preview); the history words; each row, `Buy paint, Due Fri`. On the day screen's later day: the title, the prompt's
  sentence, `Create page`, `Planned or due this day` (a header), its rows, `Events` (a header), the events rows (§14.7).
- **The largest text sizes**: headers, cards and words wrap and are never cut; a row's tag goes under its words; the
  three controls stand in a column; the square keeps its size beside the first line.
- **Light and dark**: the system's colours; nothing of the Calendar has a colour of its own but the tint of ` · Today`
  and the red of a passed tag.
- **iPad and the Mac**: the phone's arrangement at the window's full width inside the list's margins (D11); the web's
  desktop shows the same column beside a sidebar and its prompt as a popover (`future-day.tsx:89-99`): the app keeps the
  alert at every width. A click on a header or card opens the day; no pull.

### 16.11 What is built, and how it is checked

**The plan's tasks** (an estimate for the planner, who decides): the web's pull request (`calendar-days.ts`,
`day-state.ts`, the cases of §16.6 and §16.7); then natively: (1) `OffMainReader` lifted from Tasks, and the top rule
moved; (2) the Core: `DayWords`, `PagePreview`, `TodoIndex.due` and the day page's place, `CalendarTasks`,
`CalendarDays`, `EventRows`' optional page, against the cases; (3) `CalendarTaskRowView` and `CalendarList`, no screen;
(4) the cost measured (§16.7's table), the plan stopping if a bar is missed; (5) the Calendar screen and its tab (the
reading, the controls, the reselect rule, opening a day, the prompt); (6) the day screen's later day (`DayContent`'s
order, §16.6; §16.8, the prompt's sizing checked first; `createPage(on:)`); (7) on the simulator against a seeded server
(the restore helpers moved first, below), and the record; (8) his data.

**Strings and documents**: every string of §16.13 into `docs/design/native-system.md` with where it shows, in the task
that first shows it; `docs/plan/native-parity.md`'s Calendar row and its row for a future day (its "lists of what is
planned or due … are absent" goes), and the commands list (`ensure-day` from the Calendar's prompt, by the day screen).

**Two existing tests change**, in the commit that puts the Calendar in its tab: `native/Tests/AppTabBarTests.swift`'s
loop over places not built (`:52-70`) skips Calendar as it skips Tasks, and a new test says the Calendar tab holds the
Calendar screen; `native/UITests/DayUITests.swift`'s `test_a_place_not_in_the_app_yet_says_so` (`:99-117`) taps `Pages`
in place of `Calendar`.

**How it is checked:**

- **The Core, against the web**: the cases of §16.7 (`the_calendar_days_are_the_webs`, `the_preview_is_the_webs` with
  its one stated difference, the no-page events rows); `TodoIndex.due(on:)` against `getCalendarTasks`' second part on
  every case's every day; an index built without ancestry answers the same `due` as one with.
- **The lift**: the four suites of §16.9 (`TasksScreenTests`, `TasksActionTests`, `TasksListTests`, `DraftAskTests`) and
  `TasksFixtures.swift` not edited and passing, counts before and after; `OffMainReader`'s own tests.
- **The list** (hosted): each item kind's content and look values; a `CalendarList.apply` of the same rows reconfigures
  in place and builds no snapshot (a counter, as `snapshotsApplied`); another today redraws the headers; only headers
  and cards highlight; at an accessibility size the tag under the words and the controls in a column, compared as
  drawn pixels (1e.1's rule: frames alone passed a cut title).
- **The screen** (hosted, the test server): `Loading calendar…` alone with no copy; ten days from today and their
  words; a card and its preview, none for a page with nothing written; both history sentences; rows and their order and
  tags; an unopened day drawn quiet; `Earlier`, `Later`, `Today` (and `Today` not drawn on today's ten, keeping its
  place); the top on each; the tab left and back keeps the first day and scroll; tapped again, the top, then today's
  ten; midnight moves ten days that follow today and not ten set; an account change; a header and
  a card open their day on the Today tab, which then shows it; an unopened header presents the alert with its title and
  buttons; `Cancel` sends nothing; `Create page` shows the day and sends `ensure-day` once, the day screen's button
  spinning while it is out, and a failure says `Couldn't create a page · try again` there; a page made meanwhile sends
  nothing; another account by the tap sends nothing and says nothing; a reading not applied over a newer; a state with
  the same workspace reads nothing; off screen nothing is read. **A scripted answer is taken by whichever call arrives
  first** (`TestServer` answers in arrival order): a test that scripts `ensure-day`'s answer waits until every earlier
  call (a tick, a save on leaving the Today tab) has been sent and answered.
- **The large title in hosted tests** (carried from 1e.1's last CI run, `b2854d8f`): a hosted window on CI does not
  always grow a large title back after a programmatic scroll, so a hosted test of the top waits for the list to be at or
  past its top (`contentOffset.y <= -adjustedContentInset.top + 0.5`), never for the inset or the bar to match a height;
  the bar's height, expanded again, is read only by a UI test on the simulator.
- **Before the first reading and across an account change** (hosted): the list hidden and the title alone until days of
  the account shown are applied; after a change no day of the last account's is in the list, hidden or not.
- **`createPage(on:)`** (hosted): called while the day screen still shows another day, it decides from the content
  computed then and sends for `.notYet`; for a day that has a page by then, or that became today, it sends nothing and
  the day shows; with the day screen's view not in a window when `open` is called, the day is drawn when the tab
  appears, its button spinning.
- **`DayContent`'s order** (hosted): `a_later_day_whose_page_is_in_trash_has_not_happened`, `the_days_state_is_the_webs`
  against `day-page/states.json`; the day screen on such a day shows the later-day state, and `Create page` makes
  `day:<date>:2`.
- **The day screen** (hosted): on a later day without a page the prompt in the header with the configuration
  `emptyState` holds (the existing `create_page_on_a_future_day_says_it_could_not_create_when_offline` passes
  unchanged); `Planned or due this day` with the to-dos due that day and absent with none; the events rows with no
  page, labelled, their places worded with no "here", a tap going to the line on another day; nothing of these on any
  other content; the header's height following the prompt's failure line.
- **The typing budget**, once, after the day screen's task (its header and strip change; no keystroke's path should).
- **On the simulator** (UI tests, `CalendarUITests`, a seeded server of its own on **port 3748**, seeded in
  `native/scripts/ui-test.sh` as 3747 is, reached through `TEST_RUNNER_DAYTHREAD_CALENDAR_SERVER_URL`, its today
  checked equal to 3741's). **Today's page** is written with its document set directly (as the script's `setDocument`
  does), in this order, so its card reads `Wrote the plan · Called Lu` (`pagePreview` counts a to-do row's words and
  any line with a chip, and takes the first two): the heading `Notes`, the paragraphs `Wrote the plan` and `Called Lu`,
  the heading `Plan`, the plan row of `Pack the bag`, then the paragraph holding the chip `@<three days on> 10am` with
  the words `Dentist` (the later-day screen's events row). **Tomorrow's page** holds, in order, the plan rows of `Book
  the flights` and `Renew the passport` (its card `Book the flights · Renew the passport`; the second has a Due date of
  yesterday: red), and `Pay the rent` is due tomorrow with no row there (after the plan rows: the two parts' order).
  **Three days on**: no page, `Water the ferns` due on it (unopened, its quiet row), and the Dentist event. **Five days
  on** with no page and nothing, used only by the `Create page`
  test; yesterday's page with a written line (`Task history not shown yet.`) and no page the day before
  (`No page for this day · task history not shown yet.`). Seen: the ten days light and dark and at the largest size;
  `Later`, `Earlier`, `Today`; a header and a card opening their day; the alert, `Cancel`, `Create page` and the made
  page; the later day's screen with its row and events row. **Each restore throws and stops its class.** The throwing
  forms are private to the Tasks file today (`SeededServer.require`, `requireSoon`, `markSeedChanged`,
  `seedChangedMark`, `TasksUITests.swift:721-790`, `fileprivate`; `RestoreFailed`, `:709`; the class's `SeedChanged`,
  `:16`): the task moves them, unchanged, into `native/UITests/Launch.swift` beside `SeededServer` (`:187`), internal,
  so both classes use one copy; the mark's page id becomes a parameter (Tasks keeps `tasks-seed-changed`, the Calendar
  `calendar-seed-changed`). Tasks' tests read the same and pass unchanged. The `Create page` test's restore is the
  server's `{ "type": "delete-page", "pageId": <the page made>, "at": <now, ISO> }` (`at` is required,
  `command-schema.ts:119`) through `require`, which throws unless it is applied; it leaves that day as the Calendar
  first drew it (a page in Trash does not hold a later day, §16.6), so a second run makes `day:<date>:2`, which the test
  accepts. Screenshots in `tests/evidence/native-phase-1e2/`.
- **His data and his device**, by him: the Calendar on his phone against the web's phone layout, a later day's prompt,
  a scroll with no hitch he can see.

### 16.12 What 1e.2 leaves out, recorded

- **A past day's to-do history**: the web does not have the query and says so in words
  (`calendar-screen.tsx:43, 82-83`).
- **Acting on a Calendar row** (a tick, a menu): the web's row is read-only.
- **Events on the Calendar**: the web's Calendar shows none; the day screen does.
- **A Back from a day to the Calendar** (D30), and the web's desktop popover form of the prompt.
- **The tab's dot for a page with words not saved** (the web's B40, `navigation.tsx:43`): the app shows held words
  on the Today tab's status line and held button (D17).
- **`Reminders are off · Turn on here`** under a later day's events rows (`event-rows.tsx:114`): the app has no
  reminders (1g).
- **One index shared by the screens**: Tasks and the Calendar each build their own while shown; only one is shown at a
  time, so no two are built at once (1c's and 1e.1's leftover stays).
- **1e.1's four leftovers** (its plan's last Decisions) are not touched.
- **1e.3** stays as §15.13 outlines it.

### 16.13 Every string 1e.2 shows

The middle dot is U+00B7, the ellipsis U+2026; apostrophes ASCII.

| Words | Where | Source |
|---|---|---|
| `Calendar` | the tab (exists) and the screen's large title | `navigation.tsx:21`, `calendar-screen.tsx:26` |
| `Loading calendar…` | the whole screen with no copy | `calendar-screen.tsx:21` |
| `Earlier`, `Later`, `Today` | the three controls (`arrow.left`, `arrow.right`) | `calendar-screen.tsx:29-39` |
| `Dec 5`, ` · Today`, ` · Tomorrow`, ` · Yesterday`, ` · Saturday` | a day's header | `calendar-screen.tsx:52-61` |
| `Dec 5, Today, Saturday` | a day's header for VoiceOver | my words, from the section's `Dec 5, Saturday` (`:64`) |
| `Today`, `Tomorrow`, `Yesterday`, `Mon` … `Sun` | a card's title | `calendar-screen.tsx:77` |
| `Wrote the plan · Called Lu` | a card's preview: two written lines joined, cut at 160 with `…` | `pagePreview`, `page-tree.ts:193-197` |
| `Task history not shown yet.`, `No page for this day · task history not shown yet.` | a past day, with and without a page | `calendar-screen.tsx:83` |
| `Due today`, `Due Fri`, `Was due Mon`, `Start tomorrow · Due Sun 12/6`, … (never `Unscheduled`: every row is planned or due that day) | a row's tag, red when passed | `DateTag`, `date-tag.tsx:9`; held by `dates/tags.json` |
| `Buy paint, Due Fri` | a row for VoiceOver | the words and tag |
| `Tuesday, Dec 1 hasn't happened yet` | the prompt's title | the day screen's sentence (§6); the web's `Tue, Dec 1 hasn't happened yet`, `future-day.tsx:49` (D29) |
| `Cancel`, `Create page` | the prompt's buttons | `future-day.tsx:63-68` |
| `Planned or due this day` | the strip's part on a later day without a page | `future-day.tsx:113` |
| `Events` | the label row before a later day's events rows (exists) | the web's section heading there, `future-day.tsx:130` |
| `Couldn't create a page · try again`, `Create page`, `<day> hasn't happened yet` | the day screen's later day (exist) | §6 |

### 16.14 Corrections

The code as built, and the web as it is, win over these documents:

- **§15.13** said a Calendar row is "a read-only square, its words and its date tag" and that the to-dos "need from
  1e.1 … `ScreenNotice`": the Calendar shows no notice and starts no action (§16.9). It said `pagePreview` gives "its
  first two written lines": a to-do row's words are a written line for it and a `[[` link reads as nothing
  (`page-tree.ts:193-197`, `editor-document.ts:44-53`). It said the later-day state "becomes a list of its own, its
  prompt the first row": it stays the day screen's list, the prompt in its header (§16.8).
- **§6's table and §12.2, §14.1** left the web's later-day lists and its events out ("come with 1e"; "left out,
  recorded"): built here (§16.8). `docs/plan/native-parity.md:27` says they are absent: updated by the slice.
- **§15.6's "one action at a time, for the whole app"** does not cover the day screen's empty-state buttons: `act`
  (`DayViewController.swift:1759-1779`) checks only its own `running`, never `model.beginAction`. Kept as built: they
  carry no words and offer no Undo (§16.6).
- **The two rules for a day's live page**: `Workspace.dayPage` (`Days.swift:4-6`) takes a trash stamp of `""` as in
  Trash, the web (`!p.trashedAt`, `calendar-screen.tsx:42`; `dayPage`, `workspace.ts:86`) as live; `DayFacts.of`
  (`DayFacts.swift:53-56`) and `TodoIndex.dayPageId(on:)` follow the web, `DayContent` (`DayContent.swift:16-22`) the
  Core. So for such a page the Calendar shows a card while the day screen says "No page for …" or "… hasn't happened
  yet". A server never writes `""`; recorded, not changed.
- **A later day whose page is in Trash** (the coordinator's ruling, §16.6): the web's day screen shows `FutureDayState`
  there (`day-screen.tsx:51`, tested before the Trash branch at `:79-86`); the app shows "The page for … is in Trash."
  with `Restore` and `Add a new page` (`DayContent.swift:19`, checking Trash before the date). That was an unrecorded
  divergence; 1e.2 takes the web's order. **§6's table** ("The day's page is in Trash | … The page for Tuesday, Nov 3 is
  in Trash.") holds for today and earlier days only; a later day with its page in Trash is the "A future day, no page"
  row.
  **`docs/plan/native-parity.md:27`** ("a page in Trash with "Restore" and "Add a new page"") is corrected by the
  slice in the same words, and `native-system.md:44, 64` likewise.
- **§16's first version, after the builder check** (corrected in place): the Calendar row's look is a second small type
  (`TaskRowLook` has no threshold of its own: `TasksList.swift:188, 328` read `isAccessibilityCategory`, and its inks
  are read from a `TaskLists.Row`); `topInset` and `toTop` are private (`TasksViewController.swift:331-340`) and are
  moved (§16.9); the events rows on a later day are four changes, not one (§16.8); `Unscheduled` never shows on a
  Calendar row; the seed's restore helpers are `fileprivate` to the Tasks file and move to `Launch.swift`, and
  `delete-page` needs its `at` (§16.11); the reading pipeline is `OffMainReader`, not `ListReader` (a name too near
  `ListReading`).
- **Numbering**: §15.15 ends at D24 and the 1e.1 plan added D25 (`docs/plan/native-phase-1e1.md:416`), so this
  section's decisions start at D26.

### 16.15 Decisions the user may want to overrule

Ordered by how much a person would notice. Each says what the web's phone layout does, what the app does, and what it
costs to change later.

| | The web | The app | Cost to change later |
|---|---|---|---|
| D30 | A day opens at `/day/$date`, a place of its own; Back returns to the Calendar | The day opens in the Today tab, in place; the Calendar tab returns to where he left it; no Back | A second day screen pushed in the Calendar's navigation, with two editors of one page possible at once |
| D32 | `Create page` makes the page with the dialog open and pending, then opens the day; a failure closes the dialog and shows the save line | `Create page` opens the day at once and makes the page there: the day screen's button spins, a failure is its `Couldn't create a page · try again` | A pending state on the Calendar's header row and a notice for the failure |
| D29 | The prompt is a sheet-like dialog at the bottom of the phone, titled `Tue, Dec 1 hasn't happened yet` (`en-US`), closed by a tap on its backdrop | The system's centred alert, titled with the day screen's sentence in the reader's language, `Tuesday, Dec 1 hasn't happened yet`; only `Cancel` closes it (a system alert ignores a tap outside) | One string; `.actionSheet` style for the place and the tap outside (iOS 26 draws it as a menu over the row) |
| D33 | A later day without a page: a dashed box with a centred heading, a primary `Create page`, `Planned or due this day` inside it; then an `Events` heading and the rows | The system's content-unavailable prompt in the header; `Planned or due this day` as a strip `GroupBox` labelled as `Due soon` is; the events rows as the page's guest rows under the quiet `Events` label | A view of the app's own for the box, and a heading guest |
| D31 | The Calendar tab always shows today's ten days | It keeps its first day and scroll; tapped again, to the top, then today's ten (as D2) | One delegate rule |
| D28 | The card is a grey rounded box with a 1-pixel inset line, a bold title over small grey words | A subtitle cell on a configured background (secondary system background, 12-point corners, inset to the margins), no line around it | One background configuration (a stroke would be a restyle) |
| D27 | A day's header is a heading whose words are a link (underlined on hover) | A list row in the system's header text style that highlights when pressed; no chevron | One content configuration |
| D26 | `Earlier`, `Later`, `Today` are grey outlined pills in one row that does not wrap | System bordered buttons tinted the secondary colour; from the accessibility sizes one under another | One branch and one style |
| D34 | A row's tag is a grey pill | Words, footnote, secondary (red when passed), under the words from the accessibility sizes, as D15 and D6 rule for Tasks | A view per mark |
| D35 | A row's square and tag are centred on a wrapped title (`align-items: center`) | Level with the words' first line, as a Tasks row's circle and tag (the coordinator's ruling) | One alignment |

## 17. Slice 1e.3: `Repeat…` and `Blocked by…`

Written 2026-12-06 against the web as it is (`src/components/tasks-screen.tsx`, `blockers.tsx`, `blockers-view.ts`,
`todo-repeat.tsx`, `todo-repeat-view.ts`, `repeat-fields.tsx`, `property-editors.tsx`'s `EditorShell` and
`OptionsEditor`, `property-values.ts`'s `matchOptions`, `page-editor.tsx`'s row menu and phone bar, `app-shell.tsx`'s
hosts and notices, `draw-ahead.ts`, `src/domain/task-links.ts`, `todo-repeats.ts`, `repeats.ts`, `todos-source.ts`'s
`todoLine`, `workspace.ts`'s `link-tasks` and `set-todo-repeat`, `command-schema.ts`, the phone rules of
`src/styles.css`) and the app as built at main after slice 1e.2 (`cb9b35ba`; `docs/plan/native-phase-1e1.md` and
`native-phase-1e2.md`, their Corrections, "Cost, measured" and every "Decisions made while building" entry, bind here).
§15.13 is the outline this replaces. What the outline did not know, read from the code:

- **Neither editor writes a page.** `set-todo-repeat` changes only `workspace.todoRepeats`, `link-tasks` only
  `workspace.links` (`workspace.ts:1073-1149`). Neither makes a day page, moves a row or touches a document. Both are
  refused for a to-do the server does not have (`That to-do was deleted`). For a to-do with no line on a live page
  they differ: `set-todo-repeat` accepts a set-aside one with no line at all and refuses any other (`That to-do is in
  Trash`, `:1122-1123`); `link-tasks` refuses any add for such a to-do, set aside or not (`:1081-1082`), and accepts a
  removal.
- **The repeat editor sends every change as it is made**, one command per field, each with its own notice and `Undo`;
  closing it sends nothing (`todo-repeat.tsx:46, 70-74`). The web draws each ahead (`draw-ahead.ts:21`).
- **The blocker picker sends once, on any way out**: Done, a tap outside, Escape (`property-editors.tsx:417`); one
  `link-tasks` with what was added and what was taken off (`blockers.tsx:78-85`). Nothing goes while it is open.
- **The picker is not "a searchable list of open to-dos"** (§15.13): it offers every to-do of the workspace with words,
  whatever its status (done and cancelled included), that has a live line or is already linked, but itself
  (`blockers.tsx:73-75`), with those that would close a loop greyed and saying why (`loopsFor`, `:19-22`).
- **The web's day page has both entries too**: its row's `⋯` holds `Blocked by…` and `Repeat…` for an open to-do
  (`page-editor.tsx:292`), its phone bar's `More` the same (`:2605`), and its row draws the repeat mark and the
  `Blocked by` line as controls (`:297, 299`). The native day page has none of them. This is why the slice is cut
  (§17.1).

### 17.1 The cut

Three native pull requests, each after its own planning, in this order; one web pull request goes first, before
1e.3a.

| Part | Holds | Why here |
|---|---|---|
| **1e.3a The account reset, and `Repeat…`** (designed in full) | First, the account reset moved to the tab bar (1e.2's leftover, §17.3). Then `Repeat…` in the third group of a Tasks row's menu, in its four ways in (`⋯`, the context menu, the swipe's `More`, VoiceOver's actions); the repeat mark as a control; the repeat editor (`set-todo-repeat`). `Blocked by…` is absent from the menu, and the `Blocked by` line stays words | The editor needs no list of to-dos and no new cost at a year's size beyond one repeat's reading; it builds what both features share: the third group, `AppModel.change`, the reading's plumbing for a sheet, the sheet's shell |
| **1e.3b `Blocked by…`** (designed in full) | `Blocked by…` added to the third group; the blocker picker (`link-tasks`); the `Blocked by` line as a control (one blocker, a menu of several) opening a line on the Today tab (`openLine`); the anchor fix where rows are inset | The picker is the part with a cost at a year's size (3,010 options, the loops' walk, a keystroke's filter), measured on a list that exists before its screen is finished |
| **1e.3c The day page's row** (outlined, §17.15) | The same two entries in the day row's menu (the circle's menu, ⌘/, VoiceOver, the swipe's `More`), and the repeat mark and the `Blocked by` line of a day row becoming controls; the two sheets reused unchanged | The day row is a text view in `DaythreadEditor` (`TodoBlockCell`), whose marks line is one attributed label: making two of its parts tappable without taking the caret, the keyboard or a selection is its own problem, on the keystroke's path, with the typing budget at stake |

Why the cut is there: made buildable top to bottom, the two Tasks features were fourteen tasks (§17.12), above a
slice's eight to eleven; they split cleanly at the picker, since everything `Blocked by…` needs that `Repeat…` does
not (the blocker readings, the picker's list and its cost, `openLine`, the anchor) is its own, and everything they
share (the third group, `AppModel.change`, the sheet's plumbing and shell) is built once, by 1e.3a. 1e.3c only opens
the two sheets from another place. Brian may take 1f before 1e.3b or 1e.3c.

**Which part builds what, where §17.4 to §17.11 do not say it in place**: §17.3 is 1e.3a's; in §17.4 the third
group's machinery and `Repeat…` and the mark are 1e.3a's, `Blocked by…` and the line 1e.3b's; §17.5 is 1e.3a's;
§17.6 and §17.7 are 1e.3b's; in §17.8 the repeat readings, `TodoRepeat`, the schedule, `TaskLists.Row.repeatLabel`,
`TasksAsked.sheet`, `TasksReading` and the adapter are 1e.3a's, `linkedBlockers`, `isLive`, `BlockerPicker`,
`blockedByLabel`, `blockers` and the cost table 1e.3b's; in §17.9 `AppModel.change`, `sheetStartable` and the
sheet's presentation are 1e.3a's.

### 17.2 Goals, non-goals, anti-goals (1e.3a and 1e.3b)

**Goals.** 1e.3a: an account change resets Tasks and the Calendar at once, wherever he is; from any Tasks row he can
set, change or turn off its repeat, with the web's choices, order and words, and the repeat mark opens the editor.
1e.3b: from any Tasks row he can choose or take off what blocks it, and the `Blocked by` line opens the blocker's line
on its day (several: a menu of them, each opening its own). Each change is said in the notice with `Undo` while the
server can undo it.

**Non-goals** (each in §17.13 with its reason): for 1e.3a, `Blocked by…` (1e.3b); for both, the day page's row
(1e.3c); a custom rule beyond the web's fields (the
web has none); a time of day for a repeat (the web's to-do repeat has none, `todo-repeat.tsx:2`); a new to-do made
from the picker (the web's to-do picker makes none: no `onCreateOption`); the picked chips above the search (D40);
hardware-keyboard arrows and Return in the picker; anything of 1f (chips, the `/` and `@` lists, the formatting bar,
dragging lines) or 1g (reminders, `run-repeats`); the next to-do of a repeat drawn before the server makes it.

**Anti-goals.** The standing ones bind: the server is the authority and nothing predicted is stored (both commands
are sent and waited for; the web draws them ahead, D36); one action out at a time for the whole app
(`AppModel.beginAction`); an action is sent, waited for and said in a notice with `Undo`; nothing on a keystroke's path
(the picker's search filters a list made off the main actor; the day page's typing is not touched); no search of
`workspace.tasks` or `workspace.pages` per row per state (every new reading goes through `TodoIndex`, built once per
state, off the main actor); the main actor never compares workspaces; no TypeScript, no web view; Apple frameworks
only; system components with their default look. For this slice also: an editor that shows a rule the server does not
hold once an answer has come (the form is read again from every state); a picker that loses what he picked without a
word; a sheet left open over another account's to-do; a loop he can pick and only then be refused for.

### 17.3 First: the account reset from the tab bar (behaviour unchanged but for when it runs)

**The leftover** (1e.2's fix wave, "Left after"): each screen resets for another account in its `updateProperties`
(`TasksViewController.swift:190`, `CalendarViewController.swift:97`: `if let drawnOwner, owner != drawnOwner {
accountChanged() }`), which runs only while the screen is in its window (`reader.admitsUpdate()`). So a change while
Calendar is shown leaves Tasks holding the last account's holds, kept lines, notice, `shown` index and workspace until
Tasks is next shown. Nothing of it is visible or actable meanwhile; it is memory and one more way for a later change
to go wrong (1e.3a and 1e.3b add a sheet each, which must close at once on an account change).

**Settled: done, as the follow-up proposed, made idempotent.**

- **`AppModel.drawnOwner: String?`**, public, observed, stored in the class body (an `@Observable` class takes no
  stored property in an extension, 1e.1's correction): the account whose copy is drawn, `state.workspace == nil ? nil
  : state.owner`, the screens' own rule. `receive(_:)` sets it only when that value differs, so UIKit asks again only on
  an account change. (The copy going and coming, which the screens treat as a change, barely arises inside the tab
  bar: the root shows it only once a copy is drawn or the phase is ready, `RootViewController.swift:18-22`, and
  replaces it with the sign-in screen on signing out, so a new tab bar holds new screens.) The model's existing
  private `shownOwner` (`AppModel.swift:66`: the owner of the last state that showed a copy, kept through a state with
  no copy) is another rule and stays as it is; the new name is the screens' word for theirs.
- **Each screen's reset becomes `accountShown(_ owner: String?)`**, internal: `if let drawnOwner, owner != drawnOwner
  { accountChanged() }; drawnOwner = owner`, the two lines its `updateProperties` holds today, moved. The screen's
  `updateProperties` calls it where it did (its per-state window gate untouched); **the tab bar's `updateProperties`
  calls it on both screens** with `model.drawnOwner`, which it reads (registering the observation) beside
  `model.today`. Whichever runs first resets; the second finds `drawnOwner` already the new owner and does nothing. So
  the reset runs once per change, at once, whatever tab is shown.
- **A screen whose view was never loaded**: its first `accountShown` records the owner; a later change resets it
  without loading its view (`accountChanged` touches the list's data source, the reader, the notice and, for the
  Calendar, a prompt; Tasks' reset goes to the top only `if isViewLoaded`, and the Calendar's `toTop` guards
  `isViewLoaded` itself, `CalendarViewController.swift:163-164`: both as today).
- **What the sheets add to the reset** (Tasks): an open repeat editor (1e.3a) or blocker picker (1e.3b) is dismissed,
  animated, sending nothing (§17.5's "An open sheet"). The Calendar's reset dismisses its prompt as now.
- **The day screen is not changed**: its per-state reset already runs whenever a state arrives while it is shown, and it
  is the one screen whose window the account's first copy lands in.
- **Tests** (hosted, the first native task, red first): `AppTabBarTests`:
  `an_account_change_resets_tasks_at_once_while_the_calendar_shows` (holds and timers dropped, notice dismissed,
  `reader.shown` and `appliedOwner` nil, the list emptied, in the turn the tab bar's update runs, without Tasks shown);
  the same for the Calendar while Tasks shows (`from` nil, the prompt dismissed);
  `a_screen_never_shown_is_reset_without_loading_its_view`; `the_first_copy_resets_nothing`; `one_change_resets_once`
  (a counter, `accountResets`, on each screen, read by tests only). The existing account tests of `TasksScreenTests`,
  `CalendarScreenTests` and `AppTabBarTests.an_account_changed_while_another_tab_shows_holds_no_day_of_the_last_on_return`
  pass unchanged. `OffMainReader`'s contract ("`accountChanged()` whenever the owner it shows changes") holds: the
  screen calls it from its reset, as now.

### 17.4 Where the two entries are, on a Tasks row (the group, `Repeat…` and the mark: 1e.3a; `Blocked by…` and the line: 1e.3b)

**The menu's third group**, after `Another day`, untitled, as the web's (`tasks-screen.tsx:123-127`):

| Item | Words | Shown |
|---|---|---|
| `Blocked by…` (1e.3b; absent in 1e.3a) | `Blocked by…`, or `Blocked by 2…` when it has blockers (`blockedByLabel`, `blockers.tsx:23`): the count is every link of it whose blocker is still a to-do, in force or not (`linkedBlockers`, `:17`), so a to-do whose only blocker is done reads `Blocked by 1…` with no `Blocked by` line | always |
| `Repeat…` | `Repeat…`, or `Repeat · Every week…` when it repeats (`repeatMenuLabel`, `todo-repeat-view.ts:26-28`: the rule's words with a capital first letter) | when it repeats or its title is not blank after JavaScript's `trim()` ("A to-do with no words can't repeat", `tasks-screen.tsx:125-126`) |

- **`⋯`** holds the three groups, as SwiftUI builds a `Menu` when opened (§15.6). **The list's context menu** the same.
  **VoiceOver's custom actions** on the words: the three groups flattened, in order (`Plan today`, …, `Pick date…`,
  `Blocked by…`, `Repeat…`), declared reversed (1e.1, Task 6). **The swipe's `More`** sheet: the `Another day` items,
  `Pick date…`, then `Blocked by…` and `Repeat…` (the web's Tasks has no swipe; its day page's phone bar puts both in its
  `More`, `page-editor.tsx:2605`; D5 extended). **Marked (D49).**
- **Every way in reaches `TasksList.perform(_:on:)`**, the one entry point (1e.1's Question 25), with two new
  `RowAction` cases, `.editRepeat` (1e.3a) and `.pickBlockers` (1e.3b): the screen's `choose` presents the editor or
  the picker for the row's to-do. `Command.forRow` answers nil for both (as for `.pickDate`); the day screen never
  offers them before 1e.3c.
- **A held row offers neither** (its menu is off, §15.3); **while an action is out** neither is offered (the gate,
  silent, as every item). A choice whose row has left the list, or whose menu no longer holds the item, says `Not done ·
  your text is kept`, as every Tasks choice (the screen's `choose`). **For the two third-group items, "the menu still
  holds it" is matched on the action alone, not the title**: their words are live (`Blocked by 2…`, `Repeat · Every
  week…`), and a count or a rule changed while the menu was open must not turn his choice into a refusal. The other
  items keep today's match (the whole item: a menu made for another today holds other days).
- **The repeat mark is a button** (`RepeatMark`, `todo-repeat.tsx:27-34`): the `repeat` symbol at the footnote's size
  in the tertiary colour, as now, its target at least 44 points tall and the glyph plus `TaskRowLook.moreInset` each
  side wide (the web's 24-pixel button with a 44-pixel touch area, `styles.css:1102-1107`), level with the words' first
  line; a tap opens the repeat editor for the row's to-do, the same path as `Repeat…`. Disabled (the system's dimmed
  look) when the row's actions are (held, or an action out). Not drawn on a row drawn done, as now. **Marked (D46).**
  *As built (1e.3a, overruled in review): beside `⋯` on the words' first line below the accessibility text sizes; from
  them, under the words on the tag's line (after the tag, or alone at the words' leading edge), still a button, its
  own VoiceOver element after the words.*
- **The `Blocked by` line is a control** (`BlockedMark`, `blockers.tsx:32-59`), its words and place unchanged
  (footnote, secondary, one line cut at its end, under the words):
  - **one blocker**: a plain button; a tap opens that blocker's line (§17.7);
  - **several**: a SwiftUI `Menu` whose label is the line (`Blocked by 2`) and whose items are the blockers' titles in
    link order (the web's `RowMenu` of `blocked.by`, `:56-57`), each opening its line;
  - **a blocker whose line the app cannot open** (its line is not on a live day page, §17.7): one such blocker leaves
    the line as words, not a button; in the menu of several its item is disabled. **Marked (D43).**
  - a kept empty line (D23) is no control. The line is not disabled while an action is out: opening a line is not an
    action (the Calendar's `openDay` is not gated either, 1e.2's Question 10).
  *As built (1e.3b): one line cut at its end below the accessibility text sizes, as written; from them the line wraps
  (the button's words and the menu's label both), so `Blocked by` and the blocker's words are read whole. A kept line
  (D23) holds the words it had, hidden, so a wrapped line taken away by a reading leaves the row's height and the rows
  below where they were.*

### 17.5 The repeat editor (1e.3a)

**What opens.** The web opens `EditorShell` (`property-editors.tsx:160-191`): below 900 pixels a bottom sheet with a
handle, a header of the property's name (`Repeat`) over the row's title (or `Untitled`) and a quiet `Done`; from 900 a
popover from the row, 312 pixels wide (`todo-repeat.tsx:76`). The app (`native-app.md` §4: forms are SwiftUI inside
`UIHostingController`, structure and sheets UIKit):

- a `UINavigationController` whose root is a `UIHostingController` holding the form, presented by the Tasks screen with
  `modalPresentationStyle = .popover`, anchored on the row's trailing square (`TasksList.sourceRect`, the anchor rule
  of §17.7 settled), `preferredContentSize` 320 points wide; **at compact width UIKit adapts it to a sheet**, configured
  through `popoverPresentationController.adaptiveSheetPresentationController`: detents `.medium()` and `.large()`,
  starting at medium, the grabber shown (the web's handle), the area behind dimmed;
- the navigation item: `title` `Repeat`, `subtitle` the to-do's words as stored (`Untitled` when blank after
  `trim()`), iOS 26's own subtitle; one bar button at the trailing side, a plain `UIBarButtonItem` titled `Done` (the
  web's quiet link; the system's `.done` item draws a prominent checkmark in iOS 26). **Marked (D38, D39).**

**The form** (SwiftUI `Form`, the system's grouped look; rows in the web's order, `todo-repeat.tsx:78-104`):

| Row | Control | Values, in order | Shown |
|---|---|---|---|
| `Repeat` | `Picker`, the menu style | `Off`, `Daily`, `Weekly`, `Monthly`, `Yearly` (`everyNames`, `repeat-fields.tsx:6`) | always |
| `Every` | a `TextField` with the number pad (its accessibility label `Every how many`, `repeat-fields.tsx:11`), then the unit: `day`, `days`, `week`, `weeks`, `month`, `months`, `year`, `years` (`unitOf`, `todo-repeat.tsx:44`: plural unless 1) | 1 to 999 | when it repeats |
| (no label) | seven `Toggle`s in the `.button` style, the week's first day first (`inWeekOrder` with `workspace.weekStart`), each the weekday's first letter (`S`, `M`, `T`, `W`, `T`, `F`, `S`), its accessibility label the full name (`Sunday` … `Saturday`, `weekdayNames`), the group's `On these days`; the last one on is disabled (a weekly repeat always has a day, `repeat-fields.tsx:17-31`); with no weekdays stored, the slot's weekday is on | — | weekly and from its day (`repeatFields.showWeekdays`) |
| `From` | `Picker`, the menu style | `Its day`, `When it's done` | when it repeats |
| `Ends` | `Picker`, the menu style | `Never`, `On a date` | when it repeats |
| (no label) | `DatePicker`, the compact style, its label `Ends on`, days from the later of the repeat's slot and today (D47) | — | when it ends on a date |
| footer | the section's footer, the system's footnote: `nextLine` | `Next Mon, Dec 7`, `Next Sun, Nov 29 if done today`, `Ends after this one`; the year when not today's (`Wed, Nov 24, 2027`) | when it repeats |

- **From the accessibility text sizes** the seven toggles stand in two lines (four, then three), by `ViewThatFits` (the
  row, else a grid): seven do not fit a phone's width there. The web's row does not wrap. **Marked (D48).**
- **What the form shows** is read from the state drawn, never kept: the to-do and its repeat (`repeatsIn`, the open
  to-do's current repeat) from the reading of §17.8, at every reading applied while the editor is up. The values are
  `repeatFields(repeat)` (`todo-repeat-view.ts:57-63`).
- **It is presented filled.** At the tap, on the main actor, the screen computes the form's first value with
  `RepeatEditor.Value.of(taskId:index:today:weekStartsOnMonday:)` (§17.8) over the index of the reading already shown
  (`reader.shown.index`, under `appliedOwner` == the owner shown): an index lookup of one to-do and one repeat record,
  and one `nextLine` walk, no search. That reading is what the row he tapped was drawn from. If its state is not the
  state drawn now (`shown.readAt != readAtNow`), the form is presented held (below) until a reading of the state drawn
  now is applied to it. A nil value (the to-do gone or not open in that reading) presents nothing and says `Not done ·
  your text is kept`, as a choice whose row has gone.

**What a change sends**, each a command of its own, as the web's: `ruleAfter(repeat, edit, today)`
(`todo-repeat-view.ts:75-105`), case for case, held to the web's by shared cases (§17.11):

| Edit | Rule sent |
|---|---|
| `Repeat` from `Off` to a value | `{ "every": <value>, "interval": 1, "from": "schedule" }` |
| `Repeat` to `Off` | `null` |
| `Repeat` to another value | the rule with that `every` and no weekdays |
| `Every` | the rule with that interval; nothing for a value not a whole number from 1 to 999 |
| a weekday | the days on, deduplicated and sorted; none when only the slot's own weekday is on; nothing when weekly-from-its-day does not hold or no day is on |
| `From` | the rule with that `from`; `When it's done` drops the weekdays |
| `Ends` to `Never` | the rule without `until` |
| `Ends` to `On a date` | `until` the later of the slot and today, plus 28 days |
| the date | `until` that day; nothing for a day before the later of the slot and today |
| any edit whose rule equals the stored one | nothing |

The command, its keys in the web's order (`todo-repeat.tsx:73`, `command-schema.ts:93-94`), the rule's in
`ruleAfter`'s (`every`, `interval`, `from`, then `weekdays` and `until` when present):

```json
{ "type": "set-todo-repeat", "taskId": "<id>", "repeat": { "every": "week", "interval": 2, "from": "schedule", "weekdays": [1, 4] }, "today": "2026-12-06", "at": "2026-12-06T18:04:05.123Z" }
```

`today` is `model.today` (the account's day; the web sends the device's); `at` is written as `Date.toISOString()`
(the Core's `isoTime`, as `save-editor`'s).

- **`Every` is edited, then committed once** (D37). The web sends each valid keystroke (`RepeatEvery`,
  `repeat-fields.tsx:9-15`: `min={1} max={999}`, and `if (Number.isInteger(interval) && interval >= 1 && interval <=
  999) set({ interval })`); a waited command per keystroke would hold the form after the first digit, and "12" would
  send 1 first. So:
  - **While the field is first responder** every other control of the form is held (disabled, as during a send); the
    sheet's `Done` stays enabled. A tap on a weekday or a picker then does nothing but end the field's editing: one
    gesture never both sends the number and fires another control.
  - **The number pad carries the system's keyboard toolbar** with one item, `Done` (SwiftUI's
    `ToolbarItemGroup(placement: .keyboard)`; the pad has no Return). **Marked (D50).**
  - **Ending the editing** (the toolbar's `Done`; the sheet's `Done`; a swipe down; a tap outside at regular width)
    commits **one** change: `ruleAfter(shown, .interval(n), today)` when the text is a whole number from 1 to 999 that
    differs from the interval shown; nothing otherwise.
  - **An empty or invalid value on leaving** (not a whole number, under 1, over 999): the field shows the stored value
    again and nothing is sent, the web's own rule ("Empty or out of range on leaving goes back to what's stored",
    `repeat-fields.tsx:8`). No notice: nothing was asked.
  - **Closing the sheet with the field focused** commits that one change and closes; the send runs from the Tasks
    screen once the sheet is gone, and its answer is said in the Tasks notice like any other.
- **The form's hold, by state (the coordinator's ruling: held until the form SHOWS the answer).** The editor's model
  (`RepeatEditorModel`, `@Observable`, main actor) holds `phase`:

  | Phase | Controls | Entered | Left |
  |---|---|---|---|
  | `.open` | enabled, unless `model.actionIsOut` | a reading at or past `awaiting` applied; a refusal | a change chosen; the field focused |
  | `.editingEvery` | the field and `Done` only | the field becomes first responder | its editing ends (one commit or none, above) |
  | `.sending` | none (the changed control shows its new value; `Done` enabled) | a change sent (`beginAction` true) | the answer |
  | `.awaitingShow(published)` | none (the changed control still shows its new value) | the answer `.done`, with the published number of the state holding it | a reading whose `ReadAt.published` is at or past it is applied to the sheet: the form shows the answer, `.open` |

  **A refusal or failure** (`.notDone`) goes from `.sending` straight to `.open`, at once: the changed control goes
  back to the value shown, which is the last reading's (the stored rule), and nothing else changes; the notice says
  `Not done · your text is kept`. **Every change is built from the rule shown** (`ruleAfter(shown, edit, today)`, the
  last reading applied to the sheet), never from the last rule sent: nothing is predicted. Since no control is enabled
  between a send and the reading that shows its answer, the rule shown is the stored one whenever he can change it.
  What it costs: on a year's workspace the form is held for one Tasks reading after the answer, about 123 to 150 ms
  (1e.1's figures). **What it needs**: `AppModel.change` answers with the published number of the state holding the
  answer (§17.9), and `OffMainReader`'s `applied` closure gains the reading's `ReadAt` as a third argument (the
  reader has it; the Calendar ignores it), so the screen hands the sheet its value with the state it was read at.
- **While any other action is out** (`model.actionIsOut`), the controls are held the same way; the row's words behind
  are dimmed while his own change is out (`acting`, §15.3).
- **Its answer** is said on the Tasks screen's notice, as every Tasks action: the receipt's `message`, the server's
  words (`workspace.ts:1112, 1148`): `Repeats every week`, `Repeats every 2 weeks on Mon, Thu`, `Repeats every 5 days,
  from when it's done`, `Repeat off`; 8 seconds, `Undo` under §11.5's rule. The notice stands at the top of the Tasks
  screen, under the sheet's dimming at medium height and reachable once the sheet goes; the web's phone toast stands at
  the top over its sheet. **Marked (D36).**
- **Refused or failed**: the form is released at once with its values unchanged (above), and the notice says `Not done
  · your text is kept` (6 s, no `Undo`), 1e.1's ruling for every refusal on a send's path. The web says the server's words for
  `Reopen it first`, `A to-do needs words`, `That to-do was deleted`, `That to-do is in Trash`, `Invalid repeat` and
  `1,000 repeating to-dos at most`, and nothing for `Nothing to change` (`todo-repeat.tsx:40-42`). **Marked (D42).**
- **`Undo`** is the Tasks screen's `undo(_:)`, unchanged: `{ "type": "undo", "targetOperationId": "<op>" }`, `Undone`,
  `Can't undo · changed since`, `Couldn't undo · your text is kept`. While the sheet is up its `Undo` cannot be reached
  (the sheet is modal); a second change takes the server's slot and withdraws the first's `Undo`, as the web's next
  toast replaces the last.
- `Done`, a swipe down or a tap outside close it; each commits a pending `Every` first (above), then nothing more.

**An open sheet, in one place** (both sheets; the picker's lines are 1e.3b's):

| When | The repeat editor | The blocker picker |
|---|---|---|
| it is presented | filled, from the reading shown (above); held until a reading of the state drawn now is applied if that one is older | at once, with its title, subtitle, search field and an empty list, no "Loading" words (on a year's workspace the reading lands inside the sheet's own presentation); filled when the reading lands |
| a reading says the to-do is gone, or (editor) no longer open: ticked, cancelled, trashed or removed elsewhere | dismissed, animated, nothing sent, nothing said (the web's `over`, `todo-repeat.tsx:52-54`) | dismissed, animated, nothing handed, nothing said (the web's `!task`, `blockers.tsx:72`) |
| the account changes | dismissed by the screen's reset (§17.3), nothing sent; every control checks the owner the sheet was made under and does nothing for another (1e.2's prompt) | the same; `presentationControllerDidDismiss` is not called for a dismissal from code, so nothing is handed |
| its to-do's row changes from elsewhere (its rule, its title, its links, another to-do's title or line) | the form is read again from the reading; held meanwhile only while a change of his is out (the phases above) | the list is read again; what he picked is kept by id; nothing is held (nothing of his is out while it is open) |
| a reading lands while he types in the search field | — | the current query's filter is applied to the new options; the field, its text and its focus are untouched; the scroll offset is kept, clamped to the new content's height |

### 17.6 The blocker picker (1e.3b)

**What opens**: the same shell as the repeat editor (§17.5, D39): a popover from the row's trailing square at regular
width, adapted to a sheet (`.medium()`, `.large()`, grabber, dimmed) at compact width; `title` `Blocked by` (the
relation's name, `blockers.tsx:76`), `subtitle` the to-do's words (`Untitled` when blank), a plain `Done`. Its root is a
UIKit view controller (the list is long and filtered as he types, which SwiftUI's `List` and `.searchable` would put
under a SwiftUI navigation stack, which `native-app.md` §4 keeps out): a `UISearchController` in the navigation item
(`preferredSearchBarPlacement = .stacked`, under the title where the web's field is; `hidesSearchBarWhenScrolling =
false`; `obscuresBackgroundDuringPresentation = false`; `hidesNavigationBarDuringPresentation = false`, so the title,
the subtitle and `Done` stay reachable while he searches; the search bar's own Cancel as the system draws it), placeholder `Search` (`property-editors.tsx:444`),
accessibility label `Search Blocked by` (`:445`); under it a plain `UICollectionView` list.

**What it lists**, the web's rule (`BlockerPickerHost`, `blockers.tsx:73-77`), as `BlockerPicker.of` (§17.8):

- every to-do of the workspace, **in the workspace's order**, whose title is not blank after `trim()`, that is **not
  itself**, and that has a row on a live page (`liveTaskIds`: not in Trash, not a template, not a draft;
  `workspace.ts:89-93`) **or is already linked** (so one whose line went to Trash can be taken off);
- **of any status**: an open, a done, a cancelled and a set-aside to-do are all offered, as on the web (a done blocker
  holds nothing up, `task-links.ts:11-12`, but the web lists it);
- **its own sub-tasks and its parents are offered** like any other: the web has no rule about the outline;
- **a second to-do of one id: the app lists the first only**, by code units (1e.1's rule: a list holds a to-do once);
  the web lists both rows (`workspace.tasks.filter`), and the web is not changed. `blockers/picker.json` records the
  web's answer and the app's beside it (`app`), as `calendar/preview.json` does for its stated difference;
- **each row**: the title as stored, the system's `UIListContentConfiguration.valueCell()`, the title as its text;
  **picked** ones (its links, then his taps) with the system's checkmark accessory and the `selected` trait;
  **unavailable** ones (would close a loop, not picked) with their text in the tertiary colour, not selectable, the
  reason as the value cell's secondary text on the trailing side (`property-why`, `styles.css:2006`): `Waits on this
  one`, or `Would make a loop through Order tiles (deleted)` (`a to-do` for a blank title) when the loop runs through a
  deleted to-do (`loopReason`, `task-links.ts:73-79`). At the accessibility sizes the value cell stacks the reason under
  the title, the system's own.
- **Nothing offered and no query**: the list's one row is `No options yet` (`property-editors.tsx:449`), the system's
  `UIContentUnavailableConfiguration.empty()` with that secondary text, as Tasks' empty row.
- **A query with no match**: an empty list, as the web's (it shows nothing then).

**Search**, `matchOptions` (`property-values.ts:83-88`): the query trimmed and lowercased; empty, every option;
otherwise the options whose trimmed, lowercased title contains it, in their order. Each option's key is made once with
the list (off the main actor); a keystroke filters the keys and reloads the list (a plain data source, `reloadData`:
membership changes wholesale while he types, and a diffable snapshot of 3,000 items costs 34 to 40 ms, 1e.1's Task 8).
Lowercasing is Swift's `lowercased()`, the web's `toLocaleLowerCase()` in `en-US`; they differ for a few letters only
(recorded, §17.13). *As built in the web's half (1e.3a, overruled in review): the app is to match as the web does
(lowercased strings compared by UTF-16 code units, the query trimmed as JavaScript's `trim`); the 14 shared cases of
`blockers/search.json` can fail an app that does not, and they carry no `app` key.*
The keyboard stays down when it opens at compact width, the field focused at regular width (the
web's `focusField`, `:433`: down on the phone so a pick is one tap). **Decided: the keyboard stays down at compact
width also when nothing is offered**, where the web focuses the field (`focusField = wide || options.length === 0`):
the web does so because typing is then "all there is to do", to create an option, and the to-do picker creates none
(no `onCreateOption`), so a raised keyboard would only cover `No options yet`.

**Picking.** A tap on an offered row toggles it: picked rows lose their check, others gain it (appended to what is
picked); an unavailable row does nothing (`:409`). Nothing is sent while the picker is open. The picked set is kept by
id across the states drawn meanwhile; a picked to-do no longer offered stays picked.

**What goes, and when.** On **any way out** (`Done`; a swipe down or a tap outside, `presentationControllerDidDismiss`)
the picker hands the Tasks screen `BlockerPicker.change(linked:picked:)`: `add`, the picked ids not linked, in picked
order; `remove`, the linked ids not picked, in link order; nil when both are empty (nothing sent, nothing said, as the
web's). `linked` is the latest reading's. An account change dismisses it without handing anything (§17.5's "An open
sheet").

```json
{ "type": "link-tasks", "taskId": "<id>", "add": ["<blocker id>"], "remove": [], "at": "2026-12-06T18:04:05.123Z" }
```

- **Its answer**: the receipt's `message` (`workspace.ts:1101`): `Blocked by Buy paint` (one added, none taken off),
  `Unblocked` (one taken off), `2 blockers taken off`, `Blockers changed` (otherwise); 8 s, `Undo` under §11.5's rule,
  `Undo` the same `undo(_:)`.
- **Refused or failed**: `Not done · your text is kept` (D42). The server refuses a loop made meanwhile on another
  device (`Paint the fence already waits on this one`, `Would make a loop through …`), a blocker gone (`That to-do was
  deleted`, `Buy paint is in Trash`), `50 blockers at most`, `5,000 links at most`, `Invalid links`.
- **A set-aside to-do with no line** (taken off its day by `Not today`): the web offers `Blocked by…` on it, and the app
  does too (parity); the picker opens and lists as for any to-do. The server refuses any **add** for a to-do that is not
  live (`That to-do is in Trash`, `workspace.ts:1081-1082`) and accepts a removal; a refused add says `Not done · your
  text is kept`. **Marked (D51)**; the other way: the picker's options disabled for such a to-do, with a removal still
  allowed.
- **The gate**: the change goes through `beginAction`. Nothing can start an action while the picker is up (it is
  modal), so the gate refusing it is a race no path reaches; if it does, it says `Not done · your text is kept`, not
  nothing, since what he picked is lost (the one exception to "the gate is silent", recorded in §17.16).
- **It closes by itself**, handing nothing: §17.5's "An open sheet".
- **Not in it**: the web's removable chips of what is picked, above the field (`:438-443`). The checks in the list are
  the app's only sign. **Marked (D40).**

*As built (1e.3b): a picked option is always available, as the web's (it lets a picked option be tapped and hides its
reason): available is "no reason, or picked"; the reason and the tertiary colour are drawn only on an option not
picked, so one ticked that a later reading finds would now close a loop stays ticked, can be unticked, and only then is
dimmed with its reason. His picks are kept as two sets, what he ticked and what he unticked (`Picks`), applied to the
latest reading's `linked` (the plan's Questions 5), so a link added or taken off elsewhere while it is open is kept as
the other device left it, and only what he touched changes; ids compared by code units, so two forms of one letter are
two options ticked apart.*

### 17.7 The `Blocked by` line opening a line, and the anchor (1e.3b)

**Which line**: the web's `todoLine` (`todos-source.ts:106-112`): the blocker's row on its own page (`sourcePageId`),
else its first row on a live page (page order, then document order). The app opens it when that row's page is a **live
day page**: the Today tab is selected and the day screen shows that day, the line a third of the way down and tinted,
by the same path as an events row's jump (§14.7, `openEvent`'s `pendingJump` and `takePendingJump`); `Couldn't find
that line` when the line is gone by the draw. The web opens the page in Pages, with Back to Tasks
(`blockers.tsx:49-53`); a row on a document page has nowhere to go here, as an events row's (§14.7), so it is no
control (§17.4). The web says `That to-do's line is gone` when there is no line; a blocker in force always has one, so
the app never says it. **Marked (D44).**

- **How**: `TaskLists.Row.blockers` carries each blocker's `(taskId, words, opens: (day, blockId)?)`, worked out with
  the lists (§17.8), so the tap reads nothing. The tab bar hands the Tasks screen a closure, `onOpenLine: (LocalDate,
  String) -> Void`, set after `super.init` as the Calendar's are.
- **`openLine` never takes the jump on a day screen that is not in its window** (the coordinator's ruling). The day
  screen clears `pendingJump` in `viewDidDisappear` (`DayViewController.swift:428-431`) and draws nothing while away, so
  a jump taken "at once" right after the tab is selected would read stale content and a list not laid out. A new
  `DayViewController.openLine(_ blockId: String, on day: LocalDate)`: if `open` would change the day shown (`day` is
  not the day drawn), `open(day == model.today ? nil : day)`; then `pendingJump = (day, blockId)`, last, and
  `setNeedsUpdateProperties()`. It never takes the jump itself: the first draw after the screen appears does
  (`takePendingJump`, at a draw, as now, under the jump's owner, on that day's live page, `Couldn't find that line`
  when the line is gone). `openEvent` is not changed: it runs on the day screen in its window, the events row's case,
  and keeps its "at once on the day shown".
- **The order of calls from the tab bar** (`AppTabBarController.openLine(_:on:)`): (1) `selectedTab = todayTab`;
  (2) `dayScreen.openLine(blockId, on: day)`. Selecting the tab makes Tasks disappear, never the day screen, so
  nothing clears the jump after (2); `open` sets the day without clearing `pendingJump` (as `openEvent`'s cross-day
  jump relies on today); the pending jump is set last. The first draw runs once the Today tab's view is in its
  window, as §16.5's `open` from the Calendar.
- **Tests** (hosted, through the real tab bar): `a_blockers_line_opens_on_today_already_on_that_day` (the Today tab
  left on that day: nothing taken while it is away, the line tinted at the first draw after it appears) and
  `a_blockers_line_opens_on_today_left_on_another_day` (the day changed, then the line tinted at that day's first
  draw); and that a jump set while the day screen is away survives until that draw.
- **A tap is not an action** (no gate, no notice, no `Undo`), and the Tasks screen keeps its list and scroll.

**The anchor, settled** (1e.1's leftover: `sourceRect` takes x from the list's width, so where rows are inset, a notched
phone in landscape or an iPad's margins, a popover's arrow stands about that inset off `⋯`). 1e.3a anchors the
editor's popover on a row and 1e.3b the picker's; 1e.3b settles it, the editor's arrow standing as `More`'s does
until then: the x is the list's trailing edge less its trailing safe-area inset less the
trailing layout margin of the row's content, read from the visible cell's `contentView` (an open swipe slides the
cell's layout attributes, not its content's margins), then less `⋯`'s target width; with no visible cell, the middle of
the list, as now. Pinned by a hosted test that gives the list a trailing safe-area inset (`additionalSafeAreaInsets` on
its host) and reads the rect at `⋯`'s place, and by the swipe's existing screenshot.

*As built (1e.3b): the anchor's x is unchanged from 1e.1's, the list's width less the visible cell's trailing layout
margin less `⋯`'s target width. Measured (the plan's Task 7): a list cell's `directionalLayoutMargins` already hold the
safe area (`insetsLayoutMarginsFromSafeArea`), 16 and 60 points with a trailing inset of 0 and 44, so the formula
above, which takes the inset off as well, would count it twice; the hosted test pins the rect to `⋯`'s drawn ink with
and without an inset. A tap on a blocker's line whose day page went to Trash after the reading the row was drawn from
says `Couldn't find that line` at the day's first draw, as a line gone does; the jump is consumed once. An events row's
jump to a day with no live page keeps §14.7's silence.*

### 17.8 The readings

All worked out from `model.workspace` (the drawn copy, stored drafts drawn over it) and the Tasks reading's index, off
the main actor, by the Tasks screen's `OffMainReader`. `today` is `model.today`.

**What `TodoIndex` gains** (built as now; both additions in loops it already makes, with or without `ancestry`):

- (1e.3a) `todoRepeat(of taskId:) -> TodoRepeat?`: the whole record of the open to-do's current repeat (`repeatsIn`, the later of
  two winning, as now), `TodoRepeat` a new Core value (`id`, `taskId`, `slot`, `start`, `every`, `interval`,
  `weekdays`, `from`, `until`, and `rule`, the existing `RepeatRule`); `repeatRule(of:)` stays, read from it. A record
  that does not read is not in force, as now. *As built (1e.3a, overruled in review): the index keeps the rule beside
  the whole record; a record whose rule reads stays in force for the mark and the menu label even when its slot, start
  or end does not read (as the web's `repeatsIn`); `todoRepeat(of:)` is then nil and the editor shows Off.*
- (1e.3b) `linkedBlockers(of taskId:) -> [String]`: the blocker ids of every link of it that reads, in force or not, in link
  order, whose blocker is a to-do of the workspace (`linkedBlockers`, `blockers.tsx:17`), recorded in the pass over the
  links the index already makes. `blockers(of:)` (those in force) is unchanged.
- (1e.3b) `isLive(_ taskId:) -> Bool`: it has a row on a live page (`rowsByTask` holds it): `liveTaskIds`.
- (1e.3a) The three inline copies of the trash-stamp rule in `TodoIndex` (1e.2's leftover) are folded into
  `Page.isInTrash` while the file is open, answers unchanged.

**What a Tasks row gains** (`TaskLists.Row`; the four menus by key stay four; the third group is per row, built when a
menu opens, from these):

- (1e.3b) `blockedByLabel` (`Blocked by…`, `Blocked by 2…`) from `linkedBlockers(of:).count`;
- (1e.3a) `repeatLabel: String?`: `repeatMenuLabel`, nil when it does not repeat and its title is blank (no `Repeat…`);
- (1e.3b) `blockers: [TaskLists.Blocker]` for the line, in force, in link order: `taskId`, `words` (the title), `opens:
  (day: LocalDate, blockId: String)?` from `index.task(id)?.sourcePageId` and `index.rows(of:)` (the row on that page,
  else the first; `opens` when its `day` is set, a live day page);
- (1e.3a) `TaskLists.menu(of row:) -> RowMenu`: the row's key's menu plus the third group, `more` plus its items:
  `Repeat…` alone in 1e.3a, `Blocked by…` before it from 1e.3b;
- `Row.spoken` leaves out the repeat's name (1e.3a, the mark is its own element) and `Blocked by` (1e.3b, the line
  is), §17.10.

**The editor's and the picker's readings** ride on the Tasks reading (the plumbing is 1e.3a's, with the editor's
case; 1e.3b adds the picker's case). `TasksAsked` gains `sheet: TasksSheet?`
(`.repeatEditor(taskId)`, `.blockerPicker(taskId)`; cheap, no workspace); the screen's adapter around its `read` (the
five-argument `TasksViewController.Read` and `readOffMain` stay as they are) works out, after the index and the lists,
off the main actor and from the same index:

- `RepeatEditor.Value.of(taskId:, index:, today:, weekStartsOnMonday:)`: nil when the to-do is gone or not open (the
  editor closes); else its words, `repeatFields`, the weekdays in week order, the date range's start and `nextLine`.
  The same function is called once on the main actor at the tap, over the shown reading's index, to present the form
  filled (§17.5): two index lookups and one walk.
- `BlockerPicker.of(taskId:, in workspace:, index:)`: nil when the to-do is gone (the picker closes); else its words,
  `linked`, and the options in order, each `taskId`, `words`, `key` (trimmed, lowercased) and `why: String?`. One pass
  over `workspace.tasks` for the options (once per reading, never per row); `isLive` and `linkedBlockers` from the index;
  the loops from one walk: the links read once into a map by blocker, then from the to-do along "is blocked by" edges
  backwards, every to-do reached would close a loop; for each of those (few) `loopReason`'s own walk gives its words
  exactly (its first path, and the first deleted to-do on it, from `workspace.rest["deletedTasks"]`). Equal to the web's
  `loopsFor`, which walks every link once per to-do (quadratic), on every case of §17.11.

The reading's result type for Tasks becomes `TasksReading { lists: TaskLists; sheet: TasksSheetReading? }`; the
screen applies the lists as now and hands the sheet's part to the sheet shown, with the reading's `ReadAt` (which
`OffMainReader`'s `applied` now passes, §17.5's hold). Opening or closing a sheet asks a reading (the asked value
changed); the index is reused as now.

*As built (1e.3b): `TaskLists.Blocker` carries the line whole, `line: Line?` (`Line { pageId, blockId, day }`, nil
with no row on a live page), and `opens` is derived from it, so the rows compare to `tasks/lists.json`'s `line` for a
document page too. `TasksSheetReading.of` gains `workspace:` (the options are one pass over `workspace.tasks`, the
deleted to-dos are in `workspace.rest`). The linked fixture's picker offers 2,999 options, not 3,009: its ten
template to-dos have rows only on the day template, no live page. `TasksAsked` also carries an opening count, bumped at
each presentation of either sheet, so a sheet opened again while the reading asked by its closing is out is a new ask
and is filled, never answered "unchanged" with nothing to show.*

**`TodoRepeat`'s schedule, ported** (`repeats.ts:9-43`, `todo-repeats.ts:42-56`): `occurrences` (a month keeps its day
where it can; weekdays count by calendar week from the start's week, the week's first day from `workspace.weekStart`;
at most 40,000 steps), `firstOccurrenceAfter`, `nextDay` (from its day: the first occurrence after the later of the slot
and the finish day; from when it's done: the finish day plus the interval, or the slot plus the interval when that is
not after the slot; none past `until`). `nextLine` asks it with the finish day today.

**What it costs, against the figures of 1e.1 and 1e.2** (Debug, the iPhone 17 simulator, an M4; the Tasks fixture,
3,010 to-dos, 300 day pages, a year of drafts; the index reusing the last with ancestry 76 to 92 ms; Tasks' state with
`Open` 123 to 130 ms, with `Upcoming` 163 to 173, accepted; the Calendar's 98 to 115):

| Reading | What 1e.3 adds (part) | Bar (Debug, median) |
|---|---|---|
| The day screen's state drawn and its strip's index (`TypingFeelTests`) | the repeat records kept whole (1e.3a); the links' map by blocked id (1e.3b): measured in each | unchanged within the runs' spread; the typing budget once (its 10-line figure has under 0.4 ms of room on this Mac, 1e.2) |
| Tasks' state, `Open` and `Upcoming` (`test_the_tasks_reading_on_a_large_workspace`) | `repeatLabel` a row (1e.3a); `blockedByLabel` a row and `blockers` on blocked rows (1e.3b) | `Open` at most 150 ms as before; `Upcoming`'s accepted miss not worse beyond the spread |
| **Tasks' state with the picker open** (`Open`), new (1e.3b) | `BlockerPicker.of`: 3,010 to-dos once, the loops' walk | at most 150 ms; the picker's part stated alone |
| The same with the editor open (1e.3a) | one repeat's `nextLine` | unchanged within the spread (read from the code; no measurement task in 1e.3a) |
| **The picker's first apply and layout**, 3,010 options (1e.3b) | — | at most 100 ms |
| **A keystroke in the search** (1e.3b): filter and `reloadData`, 3,010 options, a one-letter query matching most | — | at most 16 ms |
| A reading applied to an open picker whose options are the same but one title (1e.3b) | the visible rows reconfigured | at most 16 ms |

The fixture gains a variant with links (`linked: true`): 600 links, chains of ten and one cycle closed through a deleted
to-do, so the loops' walk and its words are on the measured path. Measured in 1e.3b after the picker's list is built
and before it is put on the screen (§17.12, 1e.3b's task 4), 1e.1's order; a bar missed stops the plan there. The remedies, in order: keep
the picker's options between readings while `workspace.tasks` is the same storage; filter off the main actor with the
last query winning.

### 17.9 What is reused, and what is lifted

- **The same code path, reused as it is**: `TasksList.perform(_:on:)` (every way in); the Tasks screen's gate, its
  `acting` dimming, `ScreenNotice.say`, `noticeOf` and `undo(_:)` (§15.6); `model.handOverHisWords`; the engine's
  `perform` with `notOvertaking`; `OffMainReader`; `DayViewController`'s `pendingJump`; the tab bar's closures.
- **One generic step, lifted from `plan` (1e.3a)**: `AppModel.change(_ command: JSONValue, taskId:, notOvertaking:,
  owner:, notice: (JSONValue?) -> String, still:) async -> Changed`, `Changed` being `(acted: RowActed, published:
  Int?)`: his words handed over, `still()`, the to-do in the drawn workspace, `performWaited`, then `.done(text:
  notice(receipt), operationId:)` with the answer's `published` (the number §17.5's hold waits for; nil when not
  done). `RowActed` is not changed (its tests construct it). `plan` becomes a call of it that returns `.acted` (its
  notice ignoring the receipt), its tests unchanged. The new commands use it with `notice` = the receipt's `message`,
  else a composed fallback for an `already-applied` answer, which carries no receipt: `RepeatEditor.notice(rule)` (1e.3a,
  `Repeat off` or `Repeats ` and the words of the rule sent) and `BlockerPicker.notice(add:remove:titles:)` (1e.3b).
  The repeat's fallback equals the server's words: the server stores the rule sent except one normalisation, weekdays
  that are the slot's own day alone stored as none (`workspace.ts:1129-1132`), and `ruleAfter` never sends that case
  (it drops such weekdays itself, `todo-repeat-view.ts:92`), so the stored rule's words are the sent rule's.
- **The page an action names** (1e.1's ruling): neither command writes a page, so each names **the to-do's own page**
  (`sourcePageId`), the ruling's fallback, so that a to-do typed in a stored draft is saved before the server is asked
  about it; nil when it has none. A blocker typed in another page's draft is not waited for (one page only); the server
  answers `That to-do was deleted`, which says `Not done · your text is kept`.
- **`still`** for both: the account is the same, the to-do is in the drawn workspace (for the editor: open, and with
  words or a repeat), read once his words are handed over; false says `Not done · your text is kept`.
- **The send's guard (1e.3a)**: the Tasks screen's `startable` refuses any choice while something is presented
  (`TasksViewController+Actions.swift:122`); the sheets' sends go through a guard of their own, `sheetStartable`: no
  action out (else the editor's controls are disabled anyway), a copy shown, the owner the sheet was made under.
- **New in 1e.3a**: `RepeatEditorView` (SwiftUI), `RepeatEditorModel` and `RepeatEditorController`, the presentation
  helper (`TasksViewController.presentSheet(_:for:)`); in the Core `TodoRepeat`, the schedule, `RepeatEditor`,
  `Command.setTodoRepeat`. **New in 1e.3b**: `BlockerPickerViewController` (presented by the same helper);
  `DayViewController.openLine` and the tab bar's `openLine`; in the Core `BlockerPicker` and `Command.linkTasks`.

*As built (1e.3b): the picker's fallback notice is `BlockerPicker.notice(_ change:addedTitle:)`, the server's rule
worked out from the change sent and the title of the one added (trimmed, from the reading the picker shows). The
picker's send, `sendLinks`, does not go through `sheetStartable`: that guard is silent while an action is out, and the
gate refusing the commit must say `Not done · your text is kept` (§17.6, what he picked is lost); it keeps its own
guards: another account shown, silent; no copy shown or `beginAction` refused, `Not done`. Owners compared by code
units.*

### 17.10 Accessibility, sizes, the Mac and iPad

- **A row's elements, in order** (the line's element from 1e.3b; until then it stays in the words' label): the circle (`Mark Buy paint done`); the words (`Paint the fence, Unscheduled`, led
  by `under …` with a parent line), with the custom actions (§17.4); the `Blocked by` line, a button `Blocked by Buy
  paint`, or a pop-up button `Blocked by 2`, or static text when it cannot open; the repeat mark, a button `Repeats every
  week`; `⋯` (`Actions for Paint the fence`). The web's order: the words, `Blocked by`, the tag, the repeat, `⋯`.
- **The editor**: the navigation title and subtitle; `Repeat, Weekly` (a pop-up button); `Every how many, 2`, then
  `weeks` (while the field is edited, the keyboard toolbar's `Done`); `On these days`, then each toggle by its
  weekday's name with the `selected` trait; `From`, `Ends`, `Ends on`; the footer's line. Held controls read as
  dimmed. Under VoiceOver the notice is announced as every notice.
- **The picker** (1e.3b): the title, the subtitle, `Search Blocked by`, then each row: its title; `selected` when picked; dimmed,
  with its reason, when unavailable; `No options yet` alone.
- **The largest text sizes**: rows wrap; the toggles in two lines; the value cell stacks; the mark's and the line's
  targets stay at least 44 points tall; the editor and the picker go to their large detent when their content does not
  fit the medium one (the system's sheet scrolls). *As built (1e.3b): the `Blocked by` line wraps there too, a button's
  words and a menu's label, its target still at least 44 points tall; below them it stays one line cut at its end.*
- **iPad and the Mac**: popovers from the row (the web's from 900 pixels), 320 points wide; a click outside closes
  (the picker hands its change then, as the web's); on the Mac no grabber and no detents. Light and dark are the
  system's.

### 17.11 How 1e.3 is checked

**The web's pull request** (one, merged before 1e.3a; it makes both features' functions pure and writes both
features' shared cases, since they sit in the same files; nothing it shows changes):

- `src/components/blockers-view.ts` gains, moved out of `blockers.tsx` (which then calls them): `linkedBlockers`,
  `loopsFor`, `blockedByLabel`; and new: the picker's offer rule as `blockerOptions(ws, taskId)` (out of
  `BlockerPickerHost`, `:73-75`), the commit's diff as `blockerChange(linked, picked)` (out of `commit`, `:80-82`), and
  a composer `blockerPicker(ws, taskId)` giving one case.
- A new `src/components/repeat-words.ts`: `weekdayNames`, `inWeekOrder`, `everyNames`, moved out of
  `repeat-fields.tsx`, which imports them.
- `src/components/todo-repeat-view.ts` gains `unitOf` and the editor's labels (`Repeat`, `Every`, `From`, `Ends`, the
  `From` and `Ends` values, `Ends on`, `On these days`, `Every how many`), moved out of `todo-repeat.tsx` and
  `repeat-fields.tsx`, which use them.
- `src/components/task-lists.ts` gains `listRowThirdGroup({ blockedByLabel, repeatLabel })` (out of
  `tasks-screen.tsx:123-127`, which calls it), and `taskListSections`' rows gain `blockedByLabel`, `repeatLabel` and
  `blockers`.
- `scripts/export-core-fixtures.ts` writes every case below, for both parts. The Core's test of each case is written by
  the part that reads it; 1e.3b's files sit unread until then (no existing Core test reads a new file, and the two
  existing files that gain keys, `repeats/words.json` and `tasks/lists.json`, are read by key, so extra keys break
  nothing).
- Already pure `.ts`: `ruleAfter`, `repeatFields`, `nextLine`, `repeatMenuLabel`, `nextDay`, `matchOptions`,
  `loopReason`, `todoLine`.

**Shared cases** (fixed time zone, `en-US`):

| Case file | Shape and cases | Read by |
|---|---|---|
| `repeats/editor.json` | `{ name, repeat, edit, today, rule }` from `ruleAfter` (`rule` absent for "nothing", `null` for off): each row of §17.5's table; a weekday set of the slot's own day alone; an interval of 0, 1000 and 2.5; a date before the slot when the slot is after today; `Ends` on a repeat whose slot is after today; an edit equal to the rule | 1e.3a |
| `repeats/fields.json` | `{ repeat, weekStart, fields, weekOrder }` from `repeatFields` and `inWeekOrder`, week starts 0 and 1 | 1e.3a |
| `repeats/next.json` | `{ name, repeat, today, weekStart, line }` from `nextLine`: daily; weekly on Mon and Thu with each week start; every 2 weeks across a week boundary; monthly from the 31st across February; yearly from Feb 29; from when it's done (`if done today`); finished early; `until` reached (`Ends after this one`); the next in another year | 1e.3a |
| `repeats/words.json` | gains `menuLabel` beside `words` and `markName` (`Repeat · Every 5 days, from when it's done…`) | 1e.3a |
| `repeats/actions/` | `{ before, taskId, action, receipt, after }` applied by the server's own code, the Undo marker in `after`: set weekly (`Repeats every week`); weekdays of the slot's day alone stored as none; off (`Repeat off`); a done to-do refused (`Reopen it first`); a set-aside to-do with no line accepted | 1e.3a |
| `tasks/lists.json` | rows gain `repeatLabel` (read by 1e.3a), `blockedByLabel` and `blockers: [{ taskId, words, line }]`, `line` `{ pageId, lineId }` or null (from `todoLine`; read by 1e.3b), with a blank-titled to-do that repeats, one that does not, a blocker on a day page and one on a document page | both |
| `blockers/picker.json` | `{ name, workspace, taskId, title, label, linked, options: [{ taskId, words, why }], app? }` from `blockerPicker`: itself left out; a blank and a whitespace title left out; a to-do only in Trash left out, and one in Trash but linked offered; done, cancelled and set-aside to-dos offered; a sub-task and a parent offered; a blocker done (`Blocked by 1…`); a direct loop (`Waits on this one`); a loop through a deleted to-do, and through a deleted to-do with a blank title (`a to-do`); a link to a deleted to-do kept, not counted; **two to-dos of one id: the web's `options` list both, `app` lists the first only** (the stated difference, §17.6); nothing to offer | 1e.3b |
| `blockers/search.json` | `{ names, query, matches, app? }` from `matchOptions`: empty and spaces, case, a query with spaces around, `é`, `ß`, `İ` (`app` where `lowercased()` answers otherwise). *As built (1e.3a, overruled in review): no `app` key; the app is to match as the web does (code units; JavaScript's trim), and the 14 shared cases can fail an app that does not.* | 1e.3b |
| `blockers/change.json` | `{ linked, picked, add, remove }` from `blockerChange` | 1e.3b |
| `blockers/actions/` | as `repeats/actions/`: link one (`Blocked by Buy paint`); take one off (`Unblocked`); take two off (`2 blockers taken off`); add and take off (`Blockers changed`); a loop refused; an add for a set-aside to-do with no line refused, a removal for it accepted | 1e.3b |

Each command's text equal to the web's action, byte for byte, in the actions' cases.

**1e.3a, checked:**

- **The Core, against the web**: the `repeats/` cases and `tasks/lists.json`'s `repeatLabel`; `TodoIndex.todoRepeat`;
  the schedule against `repeats/next.json`; `Command.setTodoRepeat` against `repeats/actions/`. The typing budget once
  after the Core's repeat task (the index keeps the records whole).
- **The reset** (hosted): §17.3's tests, first.
- **`AppModel.change`** (hosted): `plan`'s existing tests unchanged on it; `change` answers the published number of
  the state holding the answer; the receipt's words, and the fallback for an `already-applied` answer.
- **The reading's plumbing** (hosted): a sheet asked yields `RepeatEditor.Value` with the lists; opening and closing a
  sheet asks a reading and reuses the index; `applied` hands the reading's `ReadAt`; `OffMainReaderTests` updated for
  the third argument and passing.
- **The editor** (hosted, through the screen's `presentRepeatEditor(for:)`): presented filled from the shown reading,
  and held when that reading is older than the state drawn; its rows per rule; each edit sends after his words are
  handed over, the to-do's own page named; **two edits in quick succession: the second is not accepted until the first
  is shown** (readings held by the test's gate: after `Every 2` is answered and before the reading is released, a
  weekday is refused and nothing is sent; once released, the weekday sends a rule with `interval: 2`, built from the
  rule shown); a refusal releases the form at once with its values unchanged and says `Not done · your text is kept`;
  while `Every` is edited every other control is held, the keyboard toolbar's `Done` commits once, an empty or
  out-of-range value shows the stored one and sends nothing, closing with the field focused commits once; the
  notice's words and `Undo`; §17.5's "An open sheet" table, row by row, for the editor.
- **The row** (hosted, `TasksListTests`): `Repeat…` per row (absent for a blank title with no repeat); `More`'s items;
  the custom actions' order (the on-request `TasksVoiceOverTests` updated); `Repeat…` and the mark present the
  editor; the mark disabled when the row's actions are; its target drawn as pixels at the default and the largest
  size; a choice of `Repeat…` from a menu whose title changed since it opened is taken (matched on the action).
- **On the simulator** (UI tests, `RepeatBlockerUITests`, a seeded server of its own on **port 3749**, seeded in
  `native/scripts/ui-test.sh` as 3747 and 3748 are, reached through `TEST_RUNNER_DAYTHREAD_REPEATS_SERVER_URL`, its
  today checked equal to 3741's). A server of its own rather than 3747 extended: these tests change repeats and links,
  which Tasks' rows draw, so a restore that does not land would move the Tasks class's assertions; apart, it stops only
  its own class. 1e.3a's seed: today's page with `Repeat me` (no repeat) and `Stop repeating` (daily); forty `Errand
  01` to `Errand 40` on a document page `Errands`. Seen: `Repeat…` then `Weekly`, the notice and `Undo`; the mark
  opening the editor, `Off`; `Every` typed and committed by the toolbar's `Done`; a weekday; `Ends`; light, dark and
  the largest size. Screenshots in `tests/evidence/native-phase-1e3a/`.
- **His data**, by him: a repeat set in the app reads the same on the web.

**1e.3b, checked:**

- **The Core, against the web**: the `blockers/` cases, `tasks/lists.json`'s `blockedByLabel` and `blockers`;
  `TodoIndex.linkedBlockers` and `isLive`; the loops' walk against `loopsFor` on every picker case; `Command.linkTasks`
  against `blockers/actions/`. The typing budget once after the Core's blocker task (the index gains the links' map).
- **The picker's list** (hosted, no screen): options, order, checks, reasons, `No options yet`, search, a reading
  applied mid-search (filter kept, text and focus untouched, scroll clamped).
- **The cost** of §17.8 (the 1e.3b rows), against its bars, recorded in the plan.
- **The picker on the screen** (hosted): presented at once and filled when the reading lands; Done, a swipe down and a
  tap outside each send one `link-tasks` with the diff; nothing when nothing changed; the notice's words; `Undo`; a
  refusal, an add for a set-aside to-do with no line among them; the "An open sheet" table's picker column;
  `Blocked by…` per row with its count, a choice of it from a menu whose count changed since it opened taken.
- **Opening a line** (hosted, through the real tab bar): §17.7's two tests; the line as a control (one, a menu of
  several, words when not openable); a blocker on a document page: no control; `Couldn't find that line` when it went.
- **The anchor** (hosted): the rect at `⋯`'s place with a trailing safe-area inset.
- **On the simulator**: 3749's seed extended: `Hang the shelf` blocked by `Order tiles` (on today's page) and `Measure
  the wall` (on tomorrow's page); `Mount the mirror` blocked by `Buy paint`, whose line is on `Errands`; `Fix the door`
  with `Sand the door` waiting on it (the loop's `Waits on this one`); `Plan the trip` with nothing linked. Seen:
  `Blocked by…`, a search, a pick, `Done`, the notice and `Undo`; a loop greyed with its reason; one blocker's line
  opening today's page at the line; the menu of two; a line on `Errands` as words; light, dark and the largest size.
  Screenshots in `tests/evidence/native-phase-1e3b/`.
- **His data and his device**, by him: a blocker chosen in the app draws `Blocked by` on the web; a scroll of the
  picker with no hitch he can see.

**Test rules carried to both**: each restore throws and stops its class (`SeededServer.require`, `requireSoon`, the
mark page `repeats-seed-changed`); a scripted answer is taken by whichever call arrives, so a hosted test waits for
every earlier call (a tick, a save on leaving Today) to be sent and answered first; a hosted test of the top waits on
`isAtLargeTitleTop`, never on a bar's height; an alert's action is reached through the shared helper that fails on a
non-cancel action without a handler (none is added: the sheets are not alerts); no date word is typed: every expected
word comes from the server's today (`Next …` from `Words`, `Ends` days through the shared year-proof helper of the
system calendar's day buttons, which the compact `DatePicker` presents).

### 17.12 What is built, in order

An estimate for the planner, who decides. Each list runs top to bottom: no task needs what a later one makes, and
each is one reviewable unit.

**1e.3a: the account reset, and `Repeat…`** (ten tasks, the web's included):

1. The web's pull request: both features' pure functions and every shared case of §17.11.
2. UI: the account reset from the tab bar: `AppModel.drawnOwner`, each screen's `accountShown` (§17.3).
3. Core: `TodoRepeat`, `TodoIndex.todoRepeat(of:)`, the schedule, `RepeatEditor` (fields, `ruleAfter`, `nextLine`,
   the menu's label, the notice's fallback, `Value.of`), `Command.setTodoRepeat`, the index's trash-stamp copies
   folded; the typing budget run.
4. Core: `TaskLists.Row.repeatLabel`, `TaskLists.menu(of:)` with the third group (`Repeat…` only),
   `RowAction.editRepeat`, `Row.spoken` without the repeat's name.
5. UI: `AppModel.change` and `Changed`, with `plan` moved onto it, behaviour unchanged.
6. UI: the reading's plumbing: `TasksAsked.sheet`, `TasksSheet`, `TasksReading`, the adapter around `read`,
   `OffMainReader`'s `applied` with the `ReadAt`.
7. UI: the repeat editor, presented by the screen's `presentRepeatEditor(for:)`: the presentation helper (popover,
   adapted sheet), `RepeatEditorModel`'s phases, `RepeatEditorView`, `sheetStartable`, the sends through `change`, the
   notice and `Undo`, the "An open sheet" rules for the editor.
8. UI: `Repeat…` in its four ways in (`⋯`, the context menu, `More`, the custom actions), matched on its action, and
   the repeat mark as a control, both calling `presentRepeatEditor(for:)`; the drawn tests.
9. On the simulator against 3749 (its seed and server added to `ui-test.sh`), and the record.
10. His data.

**1e.3b: `Blocked by…`** (nine tasks; the web's pull request is 1e.3a's):

1. Core: `TodoIndex.linkedBlockers` and `isLive` (the links' map), `BlockerPicker` (options, the loops' walk, search
   keys, `change`, the notice's fallback), `Command.linkTasks`; the typing budget run.
2. Core: `TaskLists.Row.blockedByLabel` and `blockers` (each blocker's line), `Blocked by…` before `Repeat…` in the
   third group, `RowAction.pickBlockers`, `Row.spoken` without `Blocked by`.
3. UI: the picker's list and search (`BlockerPickerViewController`'s content, not presented by the screen yet), its
   reading through `TasksSheet.blockerPicker`, the Tasks fixture's `linked` variant.
4. The cost measured (§17.8's 1e.3b rows) on that list, the plan stopping if a bar is missed.
5. UI: the picker on the screen: presented by the helper from `Blocked by…` in its four ways in, its commit on any way
   out, the notice, `Undo`, refusals, the "An open sheet" rules for the picker.
6. UI: `DayViewController.openLine`, the tab bar's `openLine` and `onOpenLine`; the `Blocked by` line as a control (one,
   a menu of several, words when not openable).
7. UI: the anchor where rows are inset (§17.7), for `⋯`'s popovers, `More` and both sheets.
8. On the simulator against 3749 with its seed extended, and the record.
9. His data.

**Strings and documents**, in each part's task that first shows them: every string of §17.14 into
`docs/design/native-system.md` with where it shows (its rows 102 to 106 and 170 for the mark and the line say "words
only" today: the mark's change is 1e.3a's, the line's 1e.3b's); `docs/plan/native-parity.md`'s Tasks row (D16 goes;
D36 to D39, D42, D45 to D50 come with 1e.3a, D40, D43, D44, D51 with 1e.3b) and its commands list (`set-todo-repeat`
from Tasks in 1e.3a, `link-tasks` in 1e.3b; `:172`'s "no repeat or blocker change" loses its repeat half in 1e.3a and
goes in 1e.3b).

### 17.13 What is left out, recorded

**Left out of 1e.3a** (beyond what 1e.3b and 1e.3c hold):

- **`Blocked by…`, the picker and the `Blocked by` line as a control**: 1e.3b. Until then the line stays words, as
  built.
- **The server's refusal words** in the notice (D42).
- **A time of day, or an end after a count**: the web's to-do repeat has neither.
- **The notice after a tick** of a repeating to-do (the web's Tasks says `Done` with `Undo`, `task-row.tsx:17-18`): D4
  stands; the server makes its next to-do with the tick's answer, and it appears in the lists then, as now.
- **The `aria-live` of the editor's last line**: VoiceOver reads the footer when he reaches it; the notice is announced.
- **The anchor where rows are inset**: the editor's popover arrow stands as `More`'s does until 1e.3b settles it.

**Left out of 1e.3b:**

- **The picked chips above the search** (D40) and **hardware-keyboard arrows and Return** in the picker (the web's
  highlight and `enterChoice`): a pick is a tap; the Mac and an iPad keyboard reach the rows by the system's focus.
- **A line on a page that is not a day page** opened from `Blocked by` (D43): Pages is phase 3.
- **A new to-do made from the picker**: the web's to-do picker makes none.
- **A second to-do of one id** in the picker (the web lists both; the app the first, §17.6).
- **Lowercasing in search**: `lowercased()`, not `toLocaleLowerCase('en-US')`: the same but for a few letters (the
  dotted capital `İ`), pinned by `blockers/search.json` with the app's answer stated. *As built in the web's half
  (1e.3a, overruled in review): the app is to match as the web does (lowercased strings compared by UTF-16 code units,
  the query trimmed as JavaScript's `trim`); the 14 shared cases of `blockers/search.json` can fail an app that does
  not, and they carry no `app` key.*

**Left out of both**: the day page's `Blocked by…`, `Repeat…`, repeat mark and `Blocked by` line: 1e.3c (§17.15); the
web's day row has them, the native one does not until then (**D45**). 1e.1's and 1e.2's other leftovers not named here
are not touched.

### 17.14 Every string 1e.3 shows

The middle dot is U+00B7, the ellipsis U+2026; apostrophes ASCII, as the web's.

**1e.3a:**

| Words | Where | Source |
|---|---|---|
| `Repeat…`, `Repeat · Every week…` | a Tasks row's third group; `More`'s sheet | `repeatMenuLabel`, `todo-repeat-view.ts:26-28` |
| `Repeats every week` | the repeat mark's button label (exists as its name) | `repeatMarkName`, `todo-repeat-view.ts:30-32` |
| `Repeat`, `Untitled`, `Done` | the editor's title, subtitle for a blank title, its bar button | `todo-repeat.tsx:76`, `property-editors.tsx:180-183` |
| `Repeat`, `Every`, `From`, `Ends` | the editor's rows | `todo-repeat.tsx:78, 85, 89, 95` |
| `Off`, `Daily`, `Weekly`, `Monthly`, `Yearly` | `Repeat`'s values | `todo-repeat.tsx:80`, `everyNames`, `repeat-fields.tsx:6` |
| `day`, `days`, `week`, `weeks`, `month`, `months`, `year`, `years` | after the `Every` field | `unitOf`, `todo-repeat.tsx:44` |
| `Every how many` | the field's accessibility label | `repeat-fields.tsx:11` |
| `Done` | the number pad's keyboard toolbar (new: the web's number field has none, D50) | the sheet's own `Done`, `property-editors.tsx:183` |
| `S`, `M`, `T`, `W`, `T`, `F`, `S`; `Sunday` … `Saturday`; `On these days` | the weekday toggles, their labels, their group | `repeat-fields.tsx:4, 25, 29` |
| `Its day`, `When it's done` | `From`'s values | `todo-repeat.tsx:91-92` |
| `Never`, `On a date`; `Ends on` | `Ends`'s values; the date's label | `todo-repeat.tsx:97-98, 102` |
| `Next Mon, Dec 7`, `Next Sun, Nov 29 if done today`, `Next Wed, Nov 24, 2027`, `Ends after this one` | the editor's footer | `nextLine`, `nextDayLabel`, `todo-repeat-view.ts:35-51` |
| `Repeats every week`, `Repeats every 2 weeks on Mon, Thu`, `Repeat off` | the notice after a repeat change | the receipt, `workspace.ts:1112, 1148` |
| `Undo`, `Undone`, `Can't undo · changed since`, `Couldn't undo · your text is kept`, `Not done · your text is kept` | the notice (exist) | §11.5 |

**1e.3b:**

| Words | Where | Source |
|---|---|---|
| `Blocked by…`, `Blocked by 2…` | a Tasks row's third group; `More`'s sheet | `blockedByLabel`, `blockers.tsx:23` |
| `Blocked by Buy paint`, `Blocked by 2`; the blockers' titles | the line's button or pop-up button, and its menu (exist as words) | `blockedByWords`, `blockers-view.ts:16`; `blockers.tsx:57` |
| `Blocked by`, `Untitled`, `Done` | the picker's title, subtitle for a blank title, its bar button | `blockers.tsx:76`, `property-editors.tsx:180-183` |
| `Search`, `Search Blocked by`, `No options yet` | the picker's field, its label, the empty row; the search bar's Cancel is the system's | `property-editors.tsx:444-449` |
| `Waits on this one`, `Would make a loop through Order tiles (deleted)`, `… through a to-do (deleted)` | an unavailable row's reason | `loopReason`, `task-links.ts:76-78` |
| `Blocked by Buy paint`, `Unblocked`, `2 blockers taken off`, `Blockers changed` | the notice after the picker | the receipt, `workspace.ts:1101` |
| `Couldn't find that line` | a blocker's line gone by the jump (exists) | §14.7 |

### 17.15 1e.3c, the day page's row, outlined

Holds: on a day page, for an open to-do (the web's rule, `page-editor.tsx:292`), the third group in the row's menu (the
circle's menu, ⌘/, VoiceOver's actions) after the row's own groups and before nothing else the app has (the web's
`Copy`, `Copy link to line` are absent, §11.8), and in the swipe's `More` (the web's phone bar `More`, `:2605`); the
repeat mark in the marks line and the `Blocked by` line of `TodoBlockCell` becoming controls (the mark opens the
editor, the line opens a line or a menu, §17.7: on today's page a jump within the page). Needs from 1e.3a and 1e.3b:
the two sheets and their presentation, `AppModel.change`, the readings, the commands, `openLine`. Hard parts already
seen: **the marks line is one attributed label** (`native-system.md:200`), so the mark is a text attachment, not a
view: tapping it needs a hit test on the label's glyphs or the line split into views, either on the cell that holds
the caret, without taking the caret, the keyboard or a selection (the web's `noCaret`, `blockers.tsx:26`), and without
a layout change while he types; **the sheets' readings ride on the Tasks screen's reader**, which the day screen does
not have: a sheet opened from a day row needs a reader of its own (or the day screen's), with the same hold rule;
**the page named** is the row's own page, which the day screen is typing in: its draft is saved first by the guard, as
every row action's; **the typing budget** is run before and after. `RowMenu.of` gains the group in its model and its
shared cases (`rows/menus.json` or its successor), and `RowFacts.spoken` follows §17.10's split.

**After 1e.3** come 1f (chips, the `/` and `@` lists, the formatting bar, dragging lines) and 1g (reminders on the
device, `run-repeats` on opening), as §2 has them, each designed in its own section when its turn comes.

### 17.16 Corrections

The code as built, and the web as it is, win over these documents:

- **§15.13's outline of 1e.3**: the picker is "a searchable list of open to-dos": it lists to-dos of any status with
  words, live or linked, not itself (`blockers.tsx:73-75`); "`link-tasks` and its removal": one command carries both
  (`add`, `remove`); "every N days, weeks or months": also years (`everyNames`); "from the slot or from done": the web's
  words are `Its day` and `When it's done`; "`nextLine`'s `Next Mon, Dec 7` and `Ends after this one`": also `… if done
  today` and the year when not this one's; "the repeat mark and the `Blocked by` line become controls on both screens":
  Tasks in 1e.3a (the mark) and 1e.3b (the line), the day page in 1e.3c. It did not know that neither command writes a page, that the editor sends
  per field and the picker once on leaving, or that the web's day row has both entries.
- **§15.3 and §15.12 (D16)**: the repeat mark and the `Blocked by` line are "words, not a control" and the menu has no
  third group: on Tasks the mark becomes a control in 1e.3a and the line in 1e.3b (§17.4); D16 is replaced by D43 to
  D46.
- **§11.1, §11.8**: "tapping a blocker to open its line", "the repeat editor and the Blocked by picker" left out of the
  day row: still out there until 1e.3c.
- **§16.12**: "1e.3 stays as §15.13 outlines it": it is §17.
- **1e.1's ruling "every guard says `Not done · your text is kept` but the app-wide gate"**: the picker's change, refused
  by the gate in a race no path reaches, says it too, since his picks are lost otherwise (§17.6).
- **1e.2's follow-up named the model's value `shownOwner`**: `AppModel` already has a private `shownOwner` with another
  rule (`AppModel.swift:66`); the new observed value is `drawnOwner`, the screens' word (§17.3).
- **`TasksViewController.startable`** refuses every choice while anything is presented (`+Actions.swift:122`), which
  would refuse the editor's own sends: the sheets have a guard of their own (§17.9).
- **"The page an action names" and the ruling's waits end with the answer's state** (`performWaited`): for the repeat
  editor the form waits one step further, for the reading that shows it (§17.5's hold, the coordinator's ruling), so
  `AppModel.change` answers the published number and `OffMainReader`'s `applied` passes the reading's `ReadAt`.
- **`DayViewController.openEvent`'s "take it at once on the day shown"** holds only for a screen in its window: the
  day screen clears `pendingJump` in `viewDidDisappear` (`:428-431`), so `openLine` from Tasks always leaves the jump
  pending for the first draw after the screen appears (§17.7).
- **The section's first version** (corrected in place after a builder's check, the coordinator's rulings R1 to R7):
  the cut was two parts and its build order fourteen tasks once made buildable (task 3 needed task 4's
  `todoRepeat`, the reading's plumbing was in no task, the cost was measured on a list built after it); now three
  parts (§17.1, §17.12). It said both commands accept a set-aside to-do with no line: only `set-todo-repeat` does
  (§17.6, D51). It said "take it at once on the day shown" for `openLine` (R4). It held the editor only until the
  answer arrived (R1), let the other controls fire while `Every` was edited (R2), and did not say what each sheet shows
  before its first reading (R3).
- **`docs/plan/native-parity.md:172`** ("no repeat or blocker change") and **`native-system.md:102-106, 170`** ("words
  only") are changed by the slice.
- **Numbering**: §16.15 ends at D35, so this section's decisions start at D36.

### 17.17 Decisions the user may want to overrule

Ordered by how much a person would notice. Each says what the web's phone layout does, what the app does, and what it
costs to change later.

| | The web | The app | Cost to change later |
|---|---|---|---|
| D36 | Each change in the repeat editor is drawn at once and sent behind; its toast stands at the top over the sheet, `Undo` tappable | Each change is sent and waited for, the form held until a reading shows the answer (about 150 ms more on a year's workspace); the notice stands on the Tasks screen under the sheet's dimming, its `Undo` reachable once the sheet goes | Drawing a repeat ahead (no page involved, so smaller than D21's), or a notice of the sheet's own |
| D42 | A refused repeat says the server's words (`Reopen it first`, `1,000 repeating to-dos at most`, …), `Nothing to change` nothing; a refused link the save bar's error | `Not done · your text is kept` for each (1e.1's ruling) | The receipt's error passed to the notice for two commands |
| D45 | The day page's row offers `Blocked by…` and `Repeat…`, its mark and line are controls | Not until 1e.3c; Tasks only in 1e.3a (`Repeat…`) and 1e.3b (`Blocked by…`) | 1e.3c |
| D43 | `Blocked by` opens any blocker's line, in Pages when it is on a document page; `That to-do's line is gone` when none | A blocker's line opens only on a live day page; elsewhere the line is words, or a disabled item in the menu of several | An item per page kind once Pages is built (phase 3) |
| D44 | Opening a blocker's line goes to the page's own place, Back to Tasks | The Today tab, the day opened in place, the line a third down and tinted; Tasks keeps its list | A day screen pushed in Tasks' navigation (two editors of one page, as D30) |
| D40 | The picker shows what is picked as removable chips above the search | Checkmarks in the list only | A tokens row above the list, or a picked section |
| D37 | `Every` sends each valid keystroke (1 to 999) | One change committed when his editing of the field ends; the other controls held meanwhile; an empty or out-of-range value shows the stored one and sends nothing | One commit rule |
| D50 | The number field has no keyboard toolbar (a desktop keyboard's Return, a phone's own keys) | The number pad carries the system's keyboard toolbar with `Done`, which ends the editing (the pad has no Return) | One toolbar item |
| D51 | A set-aside to-do with no line offers `Blocked by…`; the server refuses any add for it | The same (parity): the picker opens; a refused add says `Not done · your text is kept` | The picker's options disabled for such a to-do, a removal still allowed |
| D39 | A bottom sheet below 900 pixels, a popover from 900 | A popover from the row at regular width, adapted to a sheet with a medium and a large detent at compact width | One presentation style |
| D38 | `Done` is a quiet link in the sheet's header | A plain bar button titled `Done` (not the system's prominent `.done` checkmark) | One bar button style |
| D46 | The repeat mark is 24 pixels with a 44-pixel touch area that does not move anything | A button whose target is at least 44 points tall and its glyph plus 8 points each side wide, so the tag stands a few points further from `⋯` | One frame |
| D48 | The seven weekday buttons stay one row at every size | From the accessibility sizes, two lines (four, three) | One `ViewThatFits` |
| D47 | `Ends on` accepts any day from today and ignores one before its own day | The date picker offers days from the later of its own day and today | One range |
| D49 | Tasks has no swipe; the day page's phone bar `More` holds both entries | The Tasks swipe's `More` holds `Blocked by…` and `Repeat…` after `Pick date…` (D5 extended) | Two items |

## 18. Slice 1e.3c, the day page's row, designed

Written 2026-12-07 against the web as it is (`src/components/page-editor.tsx`'s row (`:286-300`) and `phoneRowBar`
(`:2585-2612`), `blockers.tsx`'s `BlockedMark` and `noCaret`, `todo-repeat.tsx`'s `RepeatMark` and its close
(`:55-66`), `task-lists.ts`'s `listRowThirdGroup`, the phone rules of `src/styles.css` for `.repeat-mark`,
`.blocked-mark` and `.editor-date-tag`) and the app as built at main after slice 1e.3b's fix wave (`f871e51f`;
`docs/plan/native-phase-1e3a.md` and `native-phase-1e3b.md`, their decisions while building, "Cost, measured", fix
waves and "Left after", bind here). §17.15 is the outline this replaces. Revised in place after its review (the
controller's rulings, §18.13's last entry). What the outline did not know, read from the code:

- **Most of the menu is already wired.** The circle's menu, ⌘/ (`presentRowMenu`), VoiceOver's actions
  (`showActions`) and the swipe's `More` (`trailingSwipeActions`) are all built from `RowFacts.menu`'s `groups` and
  `more`, and `reportRowAction` matches an item on its action alone. `RowAction` already has `editRepeat` and
  `pickBlockers`. A third group put into the day row's `RowMenu` reaches all four ways in with no change to the
  editor's menu code; what is new is the day screen's answer to the two actions (`rowRequested`, `presentMore`).
- **`RowMenu.of` is the web's `rowMenu`, and `rowMenu` has no third group.** The web composes the group outside it,
  inline, twice (`page-editor.tsx:292` for `⋯`, `:2605` for the phone bar's `More`), from the workspace
  (`blockedByLabel(workspace, id)`, the repeat). `RowMenu.of` takes no workspace and no index, and its 18 shared cases
  (`rows/menus.json`) are `rowMenu`'s. "`RowMenu.of` gains the group" (§17.15) would change a pure function's inputs and
  the shape of 18 shared cases to hold what the web does not put there (§18.4, D59).
- **The sheets are not reusable unchanged.** Both sheets' presentation, their models, their sends, their closing, the
  account's dismissal and the reading's intake are written as `TasksViewController` extensions
  (`TasksViewController+Repeat.swift`, `+Blockers.swift`) on the Tasks screen's `reader`, `sheet`, `sheetReading` and
  `sheetsPresented`. A day screen reaching them needs them lifted (§18.6, D61).
- **A sheet's action is held per send, not for the sheet's life.** Tasks begins an action (`model.beginAction`,
  `acting`) at each send (`TasksViewController+Repeat.swift:111-136`, `+Blockers.swift:101-128`) and ends it with the
  answer. The repeat editor's controls are enabled only while no action is out (`RepeatEditorModel.controlsEnabled`,
  `:84`); the day screen's `actionOut` begins the model's action in its `didSet` under a `precondition`
  (`DayViewController.swift:263-272`). Holding an action while a sheet is up would disable the editor and refuse its
  sends (§18.6).
- **The day row's to-do may not be in `model.workspace` yet.** A to-do row typed a moment ago draws from
  `Workspace.drawing(draft:of:)`, which adds a predicted to-do for it; `model.workspace` holds it only once the draft is
  saved. Its menu exists before the server has the to-do (§18.7, D63).
- **The day screen has no `accountShown`.** It checks the owner per draw: `openPage.owner`, `pendingJumpOwner`, and
  `showDay`'s early return when no copy is shown (`DayViewController.swift:159-167`, `:496-512`, `:600-609`) (§18.6).
- **`openLine(_:on:)` exists** (`DayViewController.swift:808-813`), made for Tasks in 1e.3b: it opens the day
  (`open(day == model.today ? nil : day)`) when it is not the day drawn, sets `pendingJump` and
  `pendingJumpIsABlockersLine`, and leaves the jump for the next draw, since the screen is away when Tasks calls it.
  It does not commit a composition or end editing (§18.8).
- **The marks line is a `UIListContentConfiguration`'s secondary text** in `TodoBlockCell`: one attributed string, the
  repeat mark an `NSTextAttachment` of the `repeat` symbol between ` · ` separators, `Blocked by` after a line break,
  drawn by a label the configuration owns, with the default line-break mode (a truncating one, `numberOfLines` 0). The
  app cannot ask that label where a glyph is. `LineBlockCell.hitTest` (`BlockCell.swift:240-244`) sends every touch
  that is not on a `UIControl` to the words' text view; `circle` and `planButton` are controls added on the cell above
  the content view. A tap on the marks puts the caret in the words today (`native-system.md`'s marks-line paragraph).
  The words already use the pattern of a clear measuring label under a drawing text view (`BlockCell`'s `LineTextView`
  over the configuration's text, pinned by `pinWords`, `:205-220`).
- **The line's tap cannot travel as a `RowRequest`**: a request carries a non-optional `menu`; `reportRowAction`,
  `rowRequested` and `rowStillOffers` all need one and refuse while actions are held; a done row has none, yet draws
  its `Blocked by` line (§18.4).
- **The web's targets are not 44 points on the day row.** `.repeat-mark` is 24 by 24 with a touch area of
  `inset: -4px -10px` on the phone: 32 tall and 44 wide (44 by 44 only on `.task-row`, Tasks). `.blocked-mark` is one
  16-pixel line with no enlarged area, cut with an ellipsis, and held at its height until the next scroll once it goes
  (`blockers.tsx:19-37`).
- **The `Blocked by` line of a day row already wraps at every size and is not kept** (the secondary text has no line
  limit); Tasks' line was made to wrap at the accessibility sizes and keep its height in 1e.3b's fix wave (A2). A day
  row already changes height while he types when another of its facts changes (a tick on the same page, a change from
  another device).
- **A blocker's line may be on another day.** In 3749, `Hang the shelf` waits on `Measure the wall`, whose line is on
  tomorrow's page. "On today's page a jump within the page" (§17.15) is one case of two.
- **The typing budget's 10-line bar was missed on every run of 1e.3b's fix wave** and ruled the machine's (C1). A run
  before and after (§17.15) cannot tell the slice's miss from the machine's; main and the head are run turn about
  (§18.9).
- **The web on a phone does not put focus back when the repeat editor closes** (`todo-repeat.tsx:64`: only the wide
  layout returns focus to the opener or the row).

### 18.1 Goals, non-goals, anti-goals

**Goals.** On a day page, for an open to-do, what the web's phone layout offers and Tasks already has:

1. `Blocked by…` and `Repeat…` in the row's menu, in its four ways in: the circle's menu, ⌘/, VoiceOver's actions, the
   swipe's `More`.
2. The repeat mark opening the repeat editor, the `Blocked by` line opening a blocker's line (one) or a menu of them
   (several), each without taking the caret, the keyboard or a selection, and without moving anything.
3. The two sheets, their notices and `Undo`, behaving on the day screen as on Tasks, by one implementation.
4. Typing as fast as main.

**Non-goals.** A new sheet, a new command, a new string (every word shown exists, §18.5); a Pages-kind page
(phase 3); the web's `Copy` and `Copy link to line` (§11.8); a kept `Blocked by` line after its last blocker goes.

**Anti-goals.** The slice adds no layout change while he types: no control is inserted into the row's stack, no row
grows for a control, no constraint changes on a keystroke (a row's marks changing its height is as before, D57). No
second copy of either sheet's logic. No reading of a year's workspace on the main actor for a sheet. No change to the
drawn row, byte for byte, when nothing is pressed.

### 18.2 The marks line's controls

**D52. Controls laid over the label, the drawing unchanged.** The label keeps drawing the marks line as it does. The
cell gains two transparent controls, `repeatControl` and `blockedControl`, added on the cell above the content view as
`circle` and `planButton` are, so `hitTest` already gives them their own touches and the words keep every other one.
Their frames come from a replica of the label's layout, specified so it can match:

- **Its text and paragraph:** the marks string as built (`marksText`), with the label's line-break mode and
  `numberOfLines` read back from the configuration's `secondaryTextProperties` at each build, not assumed. A
  truncating mode with `numberOfLines` 0 wraps by word in `UILabel` and truncates only a last line that does not fit;
  copied as is into TextKit 2 it would lay one line, so the replica's paragraphs take `.byWordWrapping` in that case
  and `lineBreakStrategy` `.standard`, which `UILabel` applies. Laid out by TextKit 2 (`NSTextLayoutManager` over an
  `NSTextContentStorage`, one `NSTextContainer`, no line fragment padding).
- **Its width:** the width available to the label, from the secondary guide's leading edge to the content view's
  trailing layout margin (as `pinWords` takes the words' width), not the guide's own width, which is the text's
  fitted width.
- **Its rects:** the attachment's range and the `Blocked by` paragraph's, kept in the guide's space.
- **Its frames:** set in `layoutSubviews` from the guide's frame and the kept rects; no constraint and no constraint
  constant changes there.
- **The guide:** read from the content view at each layout and compared by identity with the last (`guide !==`), as
  `pinWords` and `centreOnImageSlot` re-pin; a new guide drops the kept rects; a nil guide hides both controls.
- **When the rects are computed:** only when the frames' key changes (the marks' facts, width class, dimmed, content
  size, legibility weight) or the available width or the guide does. A keystroke that changes none costs one compare,
  which `updateConfiguration` already makes for the marks text. A control is hidden when its part is absent.
- **No caret, keyboard or selection taken.** A `UIControl` does not become first responder on a tap; the text view
  keeps the caret and the keyboard while the finger is down. What the tap then does decides the rest (§18.7, §18.8).
  A long press on a control is the control's (no text selection starts under it); a drag that starts on a control and
  moves past the system's slop cancels the control's tracking and scrolls the list, as on `circle`.
- **The alternative, and the fallback if M1 fails:** the codebase's own pattern for the words. The configuration's
  secondary text is kept as a clear measuring label (it still sizes the row), and the marks are drawn by a
  non-interactive TextKit 2 text view laid over it; the rects are asked of the view that draws. **Cost if wrong:** a
  text view per marked row, the marks' drawing changed everywhere (fallback fonts and the attachment's baseline drawn
  by another engine), each to be checked again. The replica stays primary: nothing drawn changes and no view is added
  per row. M1 decides, before anything else is built on it.

**D53. Targets as large as the band allows, never growing a row.** Each control's touch area is its part's rect grown
toward 44 by 44 points, centred, and clipped to its band: never over the words' text view's frame, `circle`, the
plan button or the other control, and never outside the cell. **A row with both** the mark and a line: the two areas
meet at the midpoint between the repeat mark's rect and the `Blocked by` paragraph's. The visible part does not move.
At the default size the marks line's band is about one footnote line and the cell's bottom margin, so the repeat
mark's area is about 44 wide and short of 44 tall, the line's as wide as its words and as tall as its band; the web's
own are 32 by 44 and 16 tall (above). M2 measures each band per size. **The alternative:** a bottom room added under a
row whose marks hold a control, so each target is 44 tall. **Cost if wrong:** rows with a repeat or a blocker become
taller than the web's and than the same row without them; undoing either way is one constant. **For his eye.**

**D54. Pressed look: the part redrawn in the tertiary colour while held.** While a control is highlighted, the marks
string is rebuilt with the control's range (the attachment, or the `Blocked by` paragraph) in `.tertiaryLabel`, the
colour a dimmed row already uses, and put back on release: a colour change in place, no layout. The marks' text cache
is keyed with the pressed part; the frames' key is not, so a press does not run the replica again. **The
alternative:** no pressed look (the web's day row has none on a phone). **Cost if wrong:** one attribute run.

**The pointer** on iPad and the Mac: each control has a `UIPointerInteraction` whose region is its part's rect (the
glyph or the line's words), not the grown touch area, with the system's highlight effect; a click is a tap.

**D55. While a row action is out, the repeat control refuses in silence.** It reports through `reportRowAction`,
which refuses while `actionsHeld`, drawn unchanged (the day row's other actions show no disabled look). Tasks' mark is
drawn disabled while its actions are held (`markEnabled`, `TaskRowView.swift:225`); the day row follows its own
row's rule. The `Blocked by` line is not held on the page shown (§18.8). **The alternative:** the repeat control drawn
in the dimmed colour while held, as Tasks' mark. **Cost if wrong:** one state.

**D56. The `Blocked by` line's three forms, as on Tasks (§17.7, `TaskRowView.swift:130-170`).** One blocker whose
line is on a live day page: a button opening it. Several: a `UIButton` with a `menu` and `showsMenuAsPrimaryAction`,
one item per blocker in link order titled as Tasks' menu titles them, an item whose blocker has no line on a live day
page disabled. One blocker with no such line: words only, the control hidden (`Mount the mirror` in 3749, whose
blocker is on `Errands`). Each names the line it opens by `Blocker.Line` (page, block, day), read from `RowFacts`
(§18.4). The control is on every to-do row that draws the line, whatever the row's status (the web's `BlockedMark` is
drawn for any to-do, `page-editor.tsx:299`); the repeat mark is drawn only on an open row, so its control too.
**The alternative:** the web's toast, `That to-do's line is gone`, for a line that cannot open. **Cost if wrong:** one
item state.

**D57. The line keeps wrapping, and is not kept after it goes: as the day row is before this slice.** The day row's
`Blocked by` paragraph wraps at every size and goes at once with its last blocker, as built since 1e.1; the control's
rect is the whole paragraph. A row already changes height while he types when one of its facts changes (a tick on the
same page, a change from another device); the slice adds no new cause. Tasks cuts its line to one below the
accessibility sizes and keeps a gone line's height (`.kept`, 1e.3b's A2). **The alternative:** Tasks' and the web's:
one line cut with an ellipsis, the old words kept in the clear colour until the list scrolls. **Cost if wrong:** the
label has one `numberOfLines` for the whole marks string, so a cut line needs a truncation on that paragraph alone
(to be measured) or D52's fallback; the keep needs the old words in the marks string and a scroll observer. Left out
(§18.10). **For his eye.**

**Measured first, before any control is built** (task 4, §18.12); each with its fallback:

- **M1, the replica against the label's ink.** Pass rule, so it can fail honestly: the label rendered with only the
  target range (the attachment, or the paragraph) in a sentinel colour and the rest clear; the ink's bounding box
  taken from the image; the ink inside the replica's rect; the horizontal edges within 1 point; the vertical edges
  within the line's typographic box (ascent to descent of the lines it spans). Cases: `.large`, `.xxxLarge`,
  `.accessibilityMedium`, `.accessibilityXXXLarge` and the bold-text weight, at compact (320 and 390 points) and
  regular width; a repeat among three marks; a date tag that wraps; a wrap leaving one word on the last line; a
  `Blocked by` of two lines; a blocker's title in a fallback font (Chinese, emoji); a right-to-left title; `Reference`
  and `Moved to` at regular width; after a rotation; after a cell's reuse, compared with a fresh cell. Fails: D52's
  fallback, its own task, before task 5.
- **M2, the bands.** The space below the words' frame and above the cell's bottom, per size, for the mark alone, the
  line alone, both stacked, and the plan button under the marks at the accessibility sizes, so D53's areas are stated
  in points per size in the plan.
- **M3, the keyboard and the first responder.** Whether the text view keeps the keyboard up behind a `.medium` sheet
  at compact width and under a popover at regular width, what the system does to the caret when the sheet goes, and
  whether a menu opened from the line's button with the keyboard up leaves the first responder alone. Recorded; D64
  ends editing before a sheet regardless.
- **M4**: VoiceOver's order and frames with the new elements (§18.3). **M5** and **M6** are the cost's (§18.9).

### 18.3 VoiceOver, sizes, the Mac and iPad

**D58. The marks element split into three.** The cell's elements become `[circle, line, marksElement?,
repeatElement?, blockedElement?, planButton?]`:

- `marksElement`: the marks without the repeat's name and without `Blocked by` (`RowFacts.spoken`, changed: §18.4),
  static text, framed on the rect of the marks paragraph (not the whole guide, which holds the line too). Absent when
  the repeat and the line are all the row has.
- `repeatElement`: the repeat control, a button labelled with the repeat's name (`Repeats every week`), no hint, as
  Tasks' mark (`TaskRowView.swift:227`).
- `blockedElement`: the line control: a button (`Blocked by Buy paint`), a pop-up button for the menu
  (`Blocked by 2`), or static text when it opens nothing.

The row's custom actions on `line` gain the third group with the rest (they are built from `menu.groups`). The
circle's label stays `Complete` and the words. **The alternative:** one marks element as now, its words unchanged,
with `Repeat…` and the blockers' lines as more custom actions. **Cost if wrong:** the custom actions already hold
`Repeat…` and `Blocked by…`, so opening a line would be the only gain of the split; folding back is one element list.
M4 confirms the order.

**Sizes.** The controls follow the label wherever it lays out, including the accessibility sizes where the plan
button moves below; the rects are recomputed on a content size change through the frames' key. Nothing about the
row's size changes for a control (D53).

**The Mac and iPad.** The pointer as §18.2 says. ⌘/ shows the row's menu with the group. Keyboard focus does not
reach the two controls (the words' text view holds focus while he types; the menu reaches both sheets).

### 18.4 The menu

**D59. The group composed beside `RowMenu.of`, by one shared function.** Core gains
`RowMenu.thirdGroup(blockedByLabel:repeatLabel:) -> Group`, the web's `listRowThirdGroup`: `Blocked by…` (with its
count), then `Repeat…` when `repeatLabel` is not nil. `TaskLists.menu(of:)` (`TaskLists.swift:332-340`) calls it in
place of its inline items. `RowFacts.of` appends it, for an open to-do with a menu, to the `groups` and to `more`;
`swipe` is unchanged. `RowMenu.of` and its 18 cases stay `rowMenu`'s, untouched. **The alternative:** §17.15's,
`RowMenu.of` gaining the group, with the labels as its new inputs. **Cost if wrong:** `RowMenu.of`'s signature and
every case of `rows/menus.json` change shape to carry two labels the web's `rowMenu` does not take; moving the call
inside later is a refactor of one function.

**Which rows.** The web's rule (`page-editor.tsx:292`, `:2593-2605`): an open to-do on a day page with a menu. A done
row has no menu; a cancelled one only `Restore` (no group, as the web's bar); a reference row and a plan row get it;
a past day's open row gets it after `Bring to today`. A to-do with no words and no repeat gets `Blocked by…` alone
(`Repeat…` needs words, as Tasks).

**D60. Where the group stands: after `Cancel task`, in the groups and in `more`.** The web's `⋯` order: `rowMenu`'s
groups, then the third (`:292`); its bar's `More`: the groups but Another day without the primary actions (so `Cancel
task`), then the third (`:2605`). The day row's `more` today is `another + [pick, cancel]`; it becomes that plus the
group. A past day's open row, whose `more` is empty today, gains `More` in its swipe holding the two (the web's bar on
a past day has a `More` too). **The alternative:** the group before `Cancel task`, so the destructive item stays last
(the platform's habit). **Cost if wrong:** one order, in one function.

**`RowFacts` gains**, read from the same `TodoIndex` that makes the marks: `repeatName` (the mark's name, held apart
from the marks for D58), `repeatLabel` and `blockedByLabel` (as `TaskLists.Row`'s), and `blockers: [Blocker]` with
each one's line. `TaskLists.todoLine(of:index:)` (`TaskLists.swift:180-186`, private) is lifted to Core as
`Blockers.line(of:index:)` and `TaskLists.Blocker` becomes Core's `Blocker`, used by both; behaviour unchanged.
`RowFacts.spoken` drops the repeat's name and `Blocked by` (§17.10's split, as `TaskLists.Row.spoken`), in the task
that adds the new elements (§18.12). `MarksKey` compares `RowFacts`, so a change in a blocker's line redraws the marks
and moves the frames, as a change in the words does.

**The web's pull request, first.** A pure `rowThirdGroup(workspace, task)` in `task-lists.ts`: null unless the to-do
is open, else `listRowThirdGroup` with `blockedByLabel` and the repeat's label (`repeat || title.trim()`);
`page-editor.tsx`'s `⋯` and `phoneRowBar` and `tasks-screen.tsx` call it in place of their inline compositions
(behaviour unchanged, the web's own tests pass). `scripts/export-core-fixtures.ts` writes
`fixtures/core/rows/third-group.json`, cases `{ name, workspace, taskId, group }`: a plain open to-do; one that
repeats; one with no words; one with no words that repeats; one with two linked blockers of which one is done; a done
one (null); a cancelled one (null); a set-aside one. Core's tests read every case through `RowFacts.of` on a row of
that to-do on today's page; `rows/menus.json` is read as before.

**Requests.** `rowRequested` and `presentMore` (`DayViewController.swift:1077`, `:1089`) answer `.editRepeat` with the
repeat editor and `.pickBlockers` with the picker (§18.6, §18.7); every other action as now. The repeat control
reports `.action(.editRepeat)` through `reportRowAction`, like a menu item.

**The line's own report path.** The line's tap is not a `RowRequest` (it has no menu and is not an action). The cell
calls a callback of its own, the list's delegate gains `lineRequested(rowID:line:)` (`Blocker.Line`), and the
`DocumentViewController` passes it on without `actionsHeld`'s check. The day screen checks it against the row's facts
at the time (the list's newest reading: the row still shows a blocker with that line, its page and block compared by
code units) and refuses in silence otherwise; then §18.8.

### 18.5 Strings

No new words. What the slice shows on a day row, each existing on Tasks (§17.14):

| Words | Where | Source |
|---|---|---|
| `Blocked by…`, `Blocked by 2…`, `Repeat…`, `Repeat · Every week…` | the day row's third group; the swipe's `More` | `blockedByLabel`, `repeatMenuLabel` |
| `Repeats every week` | the repeat control's accessibility label | `repeatMarkName` |
| `Blocked by Buy paint`, `Blocked by 2`; the blockers' titles | the line control, its menu | `blockedByWords`, `blockers.tsx:45-47` |
| every sheet's word, the notices, `Undo` | the two sheets on the day screen | §17.14 |
| `Couldn't find that line` | a blocker's line gone by the jump (exists) | §14.7 |

### 18.6 The sheets on the day screen

**D61. One implementation, lifted out of Tasks: `RowSheets`.** A main-actor class in `DaythreadUI` that owns, for one
host screen: the presentation helper (popover from an anchor, adapted to a sheet with `.medium` and `.large`, `.large`
at the accessibility sizes, the grabber, the delegate), both sheets' models and view controllers, closing and the
dismissal callbacks, the sends through `AppModel.change` with their notices and `Undo`, the keyed intake of readings
(`read(_:readAt:)`, `moved(_:)`), `sheetsPresented` (the opening count, so a sheet reopened is a new ask) and
`dismissAll()` (both sheets dismissed, nothing sent). The host hands in a `RowSheets.Site`:

- `anchor(taskId)`: the popover's source (`sourceRect`);
- `pageId`: the page each send names (§18.7);
- `began() -> Bool`: called at each send, before it goes. It is **the only code that begins an action**: the Tasks
  site's checks `sheetStartable` and calls `model.beginAction(for:)` and sets `acting`, as today; the day site's
  refuses when `model.actionIsOut`, else sets `actionOut = .row(rowID)` (whose `didSet` begins the model's action).
  False (as built): a repeat's send is dropped in silence (`RowSheets.sendRepeat`, as Tasks' was), and a picker's
  change says `Not done · your text is kept` (`sendLinks`: his picks are lost otherwise). `RowSheets` never calls
  `model.beginAction`;
- `ended()`: with the answer (`acting = nil`; `actionOut = nil`);
- `answered(Changed)`: the notice and `Undo` on the host.

No action is held while a sheet is up, only during each send, as on Tasks; so the editor's controls stay enabled
(`controlsEnabled`) and its sends start. Nothing else needs holding meanwhile: `rowRequested` already refuses while
anything is presented. What moves is the bodies of `TasksViewController+Repeat.swift` and `+Blockers.swift`; what
stays in Tasks is its reader, its `TasksAsked`, and forwarding properties (`sheet`, `sheetReading`, `repeatEditor`,
`blockerPicker`, `sheetsPresented`, `presentRepeatEditor(for:)`, `closeBlockerPicker()`, …) so that **every Tasks test
compiles and passes unchanged**. `TasksSheet` and `TasksSheetReading` keep their names. **The alternative:** the day
screen gets its own copy of the two extensions. **Cost if wrong:** two copies of the hold rule, the account's
dismissal and the sends drift; the lift is the risk of this slice for Tasks, bounded by the Tasks tests unchanged.

**What the Tasks tests must still prove unchanged**, by their own names: the editor's hold of one reading after each
send (`shownAt`, `awaiting`); a reading for another sheet, or for an earlier opening of this one, applied to nothing;
a sheet reopened is a new ask; the account change dismisses both sheets and sends nothing; the picker's one send on any
way out and nothing when unchanged; a picked option kept available (A1); ids compared by code units (`TasksSheet`'s
`==`, `CodeUnitKey`); `sheetStartable` refusing while a choice is out; the action begun at each send and ended with its
answer; the notice and `Undo` after each.

**D62. The day screen's own sheet reader.** The day screen owns an `OffMainReader<DaySheetAsked, TasksSheetReading>`,
asked `{ sheet: TasksSheet, opening: Int }`, whose read builds `TodoIndex(workspace, reusing:)` with no ancestry
pass and returns `TasksSheetReading.of(sheet, workspace:, index:, today:, weekStartsOnMonday:)`. It is asked only
while a sheet is open, with each new workspace the model publishes and on opening; its readings pass to
`RowSheets.read` with their `ReadAt`, which keeps the keying and the hold.

- **Its first index:** the first opening has no earlier index to reuse, so the day screen lends its newest one
  (`newestIndex`, of `readingIndexes`) to the reader through a hook asked at each read (`lend: () -> (Workspace,
  TodoIndex)?`); M6 states a warm bar and a cold figure.
- **After a sheet closes** the reader forgets its workspace and index: `OffMainReader` gains `forget()`, called from
  `RowSheets`' close and dismissal callbacks on the day site, so a closed sheet holds no year's index.
- **The owner and the page:** `DayViewController.dismissSheetsIfAway()`, called first in `showDay()` (every draw,
  before its `guard let workspace`): when a sheet is up and the drawn owner (`model.state.owner`) or the page shown
  (`openPage?.id`, nil when none) differs from the owner and page the sheet was opened under, compared by code units
  (`utf8.elementsEqual`, as `edit(_:in:)` compares), it calls `sheets.dismissAll()` (nothing sent) and the reader's
  `accountChanged()` (its asks reset). This covers the account changing, signing out, midnight moving the page shown,
  and a merge closing the page (`lineNotFound`'s `openPage = nil`).

**The alternative:** read the sheet from the day screen's index on the main actor (`todoIndex(of:)`, about 76 ms
reusing on a year's workspace, plus the picker's options). **Cost if wrong:** a main-actor hitch on every published
state while a sheet is open; or, the other way, one reader too many. The Tasks screen's reader is not used: its tab
may never have been loaded, and its asks are its lists'.

**What each sheet shows first.** The editor opens filled at once from the day screen's index, the one the row's facts
came from (`RepeatEditor.Value` of one to-do is cheap), with `shownAt` the model's published number and nothing
awaited; the reader's first reading replaces it when it differs. The picker opens as on Tasks before its first reading
(§17.6's rule, R3): its options are a year's size and are not built on the main actor.

### 18.7 The page being typed in

**D63. The draft handed over before a sheet opens.** On `.editRepeat` or `.pickBlockers` from a day row, in this
order:

1. Commit any composition (`document.commitComposition()`) and end editing (`view.endEditing(true)`, D64), before any
   wait.
2. Set a presenting guard (`sheetComing`): while it is set, a second ⌘/, a `More` choice or a control's tap that would
   present does nothing.
3. `await model.handOverHisWords(owner:)` (the guard every row action passes).
4. Check again with `rowStillOffers(afterHandOver:)` that the row still offers the action, that `model.workspace`
   holds the to-do, and that the page shown and the owner are those of the tap.
5. Release the guard, then present (or, refused, only release it, in silence).

A row just typed is then a to-do the server has; the sheet reads and sends for it. **The alternative:** the sheet's
reader reads the drawn workspace (`Workspace.drawing(draft:of:)`), so the sheet opens for a predicted to-do. **Cost if
wrong:** the sheet opens a save later on a just-typed row (no wait when nothing is queued); the other way, a send for a
to-do the server does not have is refused (`That to-do was deleted`) and his choice lost.

**D64. The keyboard goes down when a sheet opens, and the caret is not put back.** The sheet then has the screen to
itself at compact width, and the picker's search field takes the keyboard without a hand-over. When the sheet goes the
row is not focused again. This is the web's phone: its editor puts focus back only in the wide layout
(`todo-repeat.tsx:64`). On iPad, where the web's wide layout returns focus to the opener or the row, the app also
leaves the keyboard down. **The alternative:** the caret restored at the end of the words on close, on iPad or
everywhere. **Cost if wrong:** one first-responder call on close. **For his eye** (iPad).

**D65. The page named is the page shown.** Each send names `openPage.id` as the page its action names, as the day
row's other actions do, so the notice, `Undo` and `stillShows` (`openPage?.id == acted.pageId`) behave as theirs.
Tasks names the to-do's `sourcePageId` and keeps it. **The alternative:** `sourcePageId` on both screens. **Cost if
wrong:** a plan row on today for a to-do written elsewhere would name a page the screen does not show, so its notice
would be held off as another page's (§11.5); changing it is one argument in the site.

**While the sheet is open.** Nothing is held; each send holds the row (dimmed, `actionOut = .row(rowID)`) until its
answer. A reading that changes the row's marks (a repeat set, a blocker linked) redraws the marks line and moves the
controls with it; the row may change height then, with the keyboard down (D64). The row's draft is unchanged by
either command (neither writes a page, §17). The page shown changing under the sheet dismisses it (§18.6).

### 18.8 The line opening a line

**D66. `openLine(_:on:)` reused, made right for a tap on the screen.** The existing method (`DayViewController.swift:
808-813`) keeps its body for Tasks' call. The day screen's line path, after its check (§18.4), calls it with two
changes made inside it:

- **first**, the composition committed and editing ended, as `openEvent` does (harmless when nothing is edited, as on
  Tasks' call);
- **then**, when the line is on the page shown (`day == date`) and the screen is in its window, the jump taken at once
  (`takePendingJump()`): the row scrolled a third down and tinted (§14.7), the page not reopened (`Sand the door` to
  `Fix the door` in 3749). Otherwise, as today: `open(day == model.today ? nil : day)` when not the day drawn, and the
  jump left for the first draw (`Hang the shelf`'s menu, `Measure the wall` on tomorrow's page). `Back` is not
  offered (the day screen moves between days in place).

**While an action is out:** on the page shown, the line opens (the jump moves no data and the notice stays); to
another day it is refused in silence, as `openEvent` is (`guard !model.actionIsOut`), since opening another day drops
the pending notice and its `Undo`. It is refused while a sheet is presented (the control is under the sheet's
dimming). **The alternative:** refused on any page while an action is out, as the row's actions are. **Cost if
wrong:** one guard.

### 18.9 Cost

Nothing new on the keystroke path: the controls' rects are computed only when the frames' key, the available width or
the guide changes, and `RowFacts` gains values computed where the marks are (the day screen's reading of the list, not
the cell). The sheet's reading is off the main actor.

**Measured, with bars** (task 8, §18.12):

| | Measured | Bar |
|---|---|---|
| **M5** Typing: a keystroke into a to-do row holding the repeat mark and a `Blocked by` line of two, on the 300-line and the 10-line pages, the `linked` workspace (`measureTyping(…, linked: true)` gains the typed row's marks) | median per run | 10.56 ms and 4.0065 ms (1.5 times 7.040 and 2.671); and no slice's miss by the turn-about rule below |
| M5's per-state cost while he types in a blocker's row on the same page (its facts change at each saved state: the list's reading, the marks rebuilt, the rects again) | per saved state, printed | within main's per-state figure plus 1 ms; printed if not budgeted |
| The controls' rects, when the frames' key changes (a mark arriving) | one cell's replica layout | 1 ms at the largest size |
| `ListReading` with the blockers' lines on a year's workspace | per state, against main | within main's spread |
| **M6** The day sheet's reading off the main actor (index reusing, then the sheet's value) on a year's workspace | per reading, warm (an index lent) and cold (none) | warm 150 ms (1e.3b's picker, 132-134 ms, and the index reusing); cold stated as a figure; the memory held after close stated (zero by `forget()`) |
| The editor's first fill on the main actor | from the tap to the sheet's first frame | inside the presentation's animation |
| The editor's hold after a send | sends to the reading that shows it | one reading, as Tasks (§17.5) |

**Telling a miss from the machine.** The two budgets are absolute and this machine missed the 10-line one on every run
of 1e.3b's fix wave (C1). Main must carry the new fixture to be measured on the same rows: a test-only patch (the
fixture's marked row and the measuring call) is applied to a detached worktree of main (`git worktree add --detach`),
never committed there. Main and the head are built once each and run turn about, main, head, three pairs, in one
session with nothing else running. **The spread** is the largest difference between main's three pair medians. A miss
is the slice's only when the head's median exceeds its pair's main by more than the spread. Main over a bar where the
head is within the spread is the machine's, recorded with the numbers. A slice's miss stops the plan.

### 18.10 What is left out, recorded

- **The kept `Blocked by` line** after its last blocker goes, until a scroll (the web's hold, Tasks' `.kept`): D57.
- **A one-line `Blocked by` cut with an ellipsis**: D57; the day row wraps it, as before.
- **A pressed look beyond the recolour** (a background, a scale): D54.
- **The caret put back when a sheet goes** (the web's wide layout): D64.
- **A line on a page that is not a day page**, opened from `Blocked by`: Pages is phase 3 (D43, D56).
- **Keyboard focus on the two controls** on the Mac and iPad: the menu reaches both sheets.
- **`Copy` and `Copy link to line`** in the row's menu: §11.8.
- **A disabled look while actions are held**: D55.
- **Words in other languages**: only the app's own words are English; blockers' titles in a fallback font or a
  right-to-left script are in M1's cases, not left out.

**For his eye:** D53 (targets short of 44 tall rather than taller rows); D64 on iPad (the keyboard down after a sheet,
no caret back, where the web's wide layout returns focus); D57 (the line wrapping, not kept); D60 (the group after
`Cancel task`); and the change in what a tap on the marks does: on the repeat mark and the line it no longer puts the
caret in the words.

### 18.11 How 1e.3c is checked

**Unit tests, named by rule** (Core):

- `the_day_rows_menu_holds_the_third_group_after_cancel_task`, `…_for_a_reference_row`, `…_on_a_past_day_after_bring_to_today`;
  `a_done_or_cancelled_day_row_has_no_third_group`; `a_to_do_with_no_words_offers_blocked_by_alone`;
  `the_third_group_is_in_more_and_not_in_swipe`.
- Every case of `rows/third-group.json` through `RowFacts.of`; every case of `rows/menus.json` through `RowMenu.of`,
  unchanged; `TaskLists.menu(of:)`'s cases unchanged through `RowMenu.thirdGroup`.
- `a_day_rows_facts_hold_each_blockers_line`, `…_a_blocker_on_a_document_has_no_day`;
  `spoken_leaves_out_the_repeat_and_blocked_by`.

**Editor tests** (`RowMarksTests`, `RowActionsTests`):

- M1's cases kept as tests (`the_repeat_control_covers_the_marks_attachment`, `the_blocked_control_covers_its_paragraph`,
  by M1's pass rule, at the default and the largest size, and after reuse).
- `a_control_never_overlaps_the_words_the_circle_or_plan_for_today`; `a_row_with_both_splits_the_areas_at_the_midpoint`;
  `no_row_is_taller_with_a_control`.
- `a_tap_on_the_repeat_control_reports_edit_repeat_and_keeps_the_caret`; `…_while_actions_are_held_reports_nothing`;
  `a_press_does_not_run_the_replica_again`.
- `one_openable_blocker_is_a_button`, `several_are_a_menu_with_an_unopenable_one_disabled`,
  `one_unopenable_blocker_is_words`; `the_line_reports_its_line_while_actions_are_held`, `…_on_a_done_row`.
- `the_elements_are_circle_words_marks_repeat_line_plan`; `the_marks_element_says_no_repeat_and_no_blocked_by`.
- `a_keystroke_that_keeps_the_marks_does_not_move_the_controls`; `a_new_secondary_guide_is_taken_by_identity`.

**Existing tests that change**, each with what it now asserts:

- `RowActionsTests.the_swipe_per_kind_of_row` (`DaythreadEditorTests`): the past day's open row is
  `["Bring to today", "More"]`, not `["Bring to today"]`; the others unchanged; `Cancel task` still never in the swipe.
- `RowActionsTests.voiceover_custom_actions_are_the_rows_actions`: rows 0 and 1 end with `Blocked by…`, `Repeat…`
  after `Cancel task` (their to-dos have words); the done row none; the cancelled row `["Restore"]` only.
- `RowActionsTests.the_circles_menu_items_in_order_per_kind_of_row` and `each_action_is_reported_once_with_its_row`:
  the third group after `Cancel task`, and `menu.more`'s titles ending `…, "Cancel task", "Blocked by…", "Repeat…"`;
  `.action(.pickBlockers)` and `.action(.editRepeat)` reported once each.
- `RowActionTests.more_opens_the_action_sheet_with_the_rest_in_the_webs_order` (`native/Tests`): `More`'s sheet lists
  `…, "Pick date…", "Cancel task", "Blocked by…", "Repeat…", "Cancel"`.
- `RowUITests.test_the_circles_menu_holds_every_action`: the expected list ends with `Blocked by…` and `Repeat…`.
- `RowUITests.test_cancel_and_restore`: unchanged (a cancelled row has no group); its "nothing more" kept.

**Day screen tests** (`DaythreadUI`, the hosted fixtures):

- `edit_repeat_from_a_day_row_presents_the_editor_after_the_hand_over`; `…_for_a_row_just_typed_waits_for_its_to_do`;
  `…_ends_editing_before_the_wait`; `a_second_request_during_the_hand_over_does_nothing`; `…_names_the_page_shown`;
  `pick_blockers_from_a_day_row_presents_the_picker`.
- `no_action_is_out_while_a_day_sheet_is_up`; `each_send_begins_and_ends_one_action`; `the_editor_s_controls_are_enabled_on_the_day_screen`.
- `a_day_sheets_reading_for_an_earlier_opening_is_applied_to_nothing`;
  `another_owner_drawn_dismisses_a_day_sheet_sends_nothing_and_resets_the_reader`;
  `the_page_shown_changing_dismisses_a_day_sheet`; `a_closed_day_sheet_leaves_the_reader_holding_no_index`;
  `the_first_reading_reuses_the_lent_index`.
- `open_line_on_the_page_shown_jumps_at_once`; `open_line_on_another_day_opens_it_and_jumps_at_its_draw`;
  `open_line_on_the_page_shown_while_an_action_is_out_still_jumps`; `open_line_to_another_day_while_an_action_is_out_does_nothing`;
  `a_line_no_longer_shown_by_the_row_does_nothing`; `a_line_gone_by_the_jump_says_couldnt_find_that_line`;
  `open_line_from_tasks_still_waits_for_the_first_draw` (the existing behaviour).
- Every Tasks sheet test, unchanged (§18.6).

**On the simulator** against 3749, its seed unchanged: a new class `DayRowSheetsUITests`: `Stop repeating`'s mark
opening the editor and a change's notice and `Undo`; `Repeat…` and `Blocked by…` from the circle's menu and from the
swipe's `More`; `Sand the door`'s line jumping to `Fix the door` within today's page; `Hang the shelf`'s menu of two,
`Measure the wall` opening tomorrow's page at the line; `Mount the mirror`'s line as words; a tap on `Call mum`'s
date tag still putting the caret in the words. Screenshots at the default and the largest accessibility size, light
and dark, of a row with the mark and a line of one and of two, the pressed look, and each sheet over the day page, in
`tests/evidence/native-phase-1e3c/`. The class follows §17.11's test rules.

**By hand:** VoiceOver's order on a row with every element (M4); the pointer over both controls on the Mac and iPad,
and ⌘/; a swipe started on a control scrolls or swipes and does not open it; a sheet opened at compact and regular
width; his data on his device: a repeat set from the day page shows on the web, a blocker's line opened from today's
page.

**Documents**, in the task that first shows each: `native-system.md`'s marks-line paragraph (the repeat mark and the
line are controls, the rest still puts the caret in the words) and its rows for the day page's `Blocked by` and the
marks' VoiceOver label; `native-parity.md`'s day-row entries (`:64-65`, the editor and the picker no longer absent,
D45 done) and `:32`.

### 18.12 What is built, in order

An estimate for the planner, who decides. Ten tasks, the web's included.

1. **The web's pull request**: `rowThirdGroup`, its three callers, `rows/third-group.json` and its README entry.
2. **Core**: `RowMenu.thirdGroup` (Tasks' `menu(of:)` on it), `Blocker` and `Blockers.line(of:index:)` lifted,
   `RowFacts`' new values (`repeatName`, the labels, `blockers`). The day row's menu is not changed here, nor
   `spoken`; the typing budget run turn about.
3. **UI: `RowSheets` lifted out of Tasks**, with `Site.began` the only code that begins an action; Tasks forwarding;
   every Tasks test unchanged and passing.
4. **Measure M1 and M2** in an editor test harness, by M1's pass rule; the plan stops on a failed M1 and takes D52's
   fallback as its own task before task 5.
5. **Editor: the controls and their elements** on `TodoBlockCell`: the replica (as §18.2 specifies), the frames in
   `layoutSubviews`, the touch areas and the split rule, the pressed look on its own key, the pointer, the line's three
   forms; the new VoiceOver elements and `spoken`'s split with them; the repeat control reporting through
   `reportRowAction` (tested with a menu holding `editRepeat`); the line's own report path in the editor
   (`lineRequested(rowID:line:)`, not held). The drawn tests.
6. **UI: the third group and the sheets on the day screen**, in one task: `RowFacts.of` appending the group (the
   shared cases read); `rowRequested` and `presentMore` answering both actions; the hand-over in its order with the
   presenting guard; the day site (`began`, `ended`, the page shown); the reader with its lent index and `forget()`;
   `dismissSheetsIfAway()` in `showDay()`; the existing tests that change (§18.11); M3 recorded.
7. **UI: the line opening a line** on the day screen: the screen's check of `lineRequested`, `openLine(_:on:)` with its
   commit and at-once jump, the action-out rule; Tasks' call unchanged.
8. **The cost**: M5 turn about against a detached main carrying the test-only patch, its per-state figure, M6 warm and
   cold; the table's rows; the plan stops on a slice's miss.
9. **On the simulator** against 3749, the screenshots, M4 and the record; the documents.
10. **His data.**

**Side by side:** 1, 3 and 4 need nothing of each other and can be built at once (2 reads 1's cases, so it starts when
they are exported; its Swift can be written before). 5 needs 2 and 4 (M1 passed, or its fallback built); 6 needs 2
and 3, not 5 (the menu reaches the sheets without the controls). 5 and 6 can be built side by side; 7 needs 5's report
path and 6; 8 needs 5, 6 and 7; 9 and 10 last.

### 18.13 Corrections

The code as built, and the web as it is, win over these documents:

- **§17.15's "`RowMenu.of` gains the group in its model and its shared cases (`rows/menus.json` or its successor)"**:
  `RowMenu.of` is the web's `rowMenu`, which has no third group and takes no workspace; the group is composed beside
  it, in `RowFacts.of`, from a shared function, with new cases of its own (D59). `rows/menus.json` is unchanged.
- **§17.1's "the two sheets reused unchanged"**: they are written as Tasks extensions on Tasks' reader; they are lifted
  into `RowSheets` (D61), unchanged in behaviour.
- **§17.15's "a hit test on the label's glyphs or the line split into views"**: neither; controls laid over the
  label, placed by a replica of its layout (D52), the fallback the words' own pattern. The label's layout cannot be
  asked.
- **§17.15's "on today's page a jump within the page"**: the line is on the page shown or on another day page; both
  are designed, through the existing `openLine(_:on:)` (D66).
- **§17.15's "the readings ride on the Tasks screen's reader … a reader of its own (or the day screen's)"**: a reader
  of the day screen's own, asked only while a sheet is open, forgetting after it closes (D62).
- **§17.15's "the page named is the row's own page"**: it is the page shown, as the day row's other actions name
  (D65), not the to-do's `sourcePageId` as Tasks names; and the to-do of a row just typed is not in `model.workspace`
  until its draft is handed over (D63).
- **The brief's 44-point targets**: no row grows for a control (an anti-goal), so the targets are as large as the band
  allows (D53); the web's own are 32 and 16 tall on the day row.
- **§17.15's "the typing budget is run before and after"**: run turn about with main carrying the same fixture
  (§18.9), since the machine missed the 10-line bar on every run (1e.3b's C1).
- **§11.1's and §11.8's "tapping a blocker to open its line", "the repeat editor and the Blocked by picker" left out**:
  built here.
- **`native-system.md`'s marks-line paragraph** ("a tap on the marks puts the caret in the words … VoiceOver reads the
  marks as one element"): no longer for the repeat mark and the `Blocked by` line (D52, D58).
- **This section's first version** (corrected in place after its review, the controller's rulings): it held
  `actionOut` for a sheet's life, which disables the editor's controls and refuses its sends (now per send, `Site.began`
  the only begin, §18.6); it sent the line's tap as `RowRequest.Kind.openLine`, which needs a menu and is held (now its
  own path, §18.4); it gave the day screen an `accountShown` it does not have (now `dismissSheetsIfAway()` in
  `showDay()`, §18.6); it designed a new line path beside the existing `openLine(_:on:)` (now that method, §18.8) and
  let the line open another day while an action is out (now refused, D66); it gave D57 the wrong reason, D64 the wrong
  web, D52 split views as its fallback and a replica that would lay one line; it left M1 without a pass rule, M5 without
  main carrying the fixture or a defined spread, and the existing tests that change unnamed; its order put the third
  group in the Core task, ahead of the task that answers it.
- **Numbering**: §17.17 ends at D51, so this section's decisions start at D52.

### 18.14 Decisions the user may want to overrule

Ordered by how much a person would notice.

| | The web | The app | Cost to change later |
|---|---|---|---|
| D53 | The repeat mark's touch area 32 by 44, the line's 16 tall, no row grows | Each area grown toward 44 within its band, split at the midpoint when both; no row grows | A bottom room under rows with a control: taller rows |
| D64 | On a phone, no focus put back when the editor closes; in the wide layout, the opener or the row | The keyboard goes down when a sheet opens and no caret is put back, on iPad too | One first-responder call on close |
| D57 | `Blocked by` one line, cut; held until a scroll once it goes (Tasks the same below the accessibility sizes) | Wraps; goes at once, as the day row before this slice | A per-paragraph truncation or D52's fallback, and a scroll observer |
| D60 | The third group after `Cancel task`, in `⋯` and the bar's `More` | The same; a past day's open row gains `More` in its swipe | One order |
| D58 | Per control: the mark a button, the line a button or a menu | The marks element split: the marks, the repeat button, the line's button or pop-up. VoiceOver reads the day row's repeat then its line, and the Tasks row's line then its repeat, each following its own row's visual order | One element list |
| D54 | No pressed look on a phone | The part recoloured tertiary while held, on its own cache key | One attribute run |
| D66 | A blocker's line opens its page's place, in Pages for a document | The existing `openLine` with a commit first and an at-once jump on the page shown; another day opened in place; while an action is out, only on the page shown | One guard |
| D65 | The page shown (one editor per page) | The page shown, not the to-do's `sourcePageId` as Tasks | One argument |
| D56 | A line that cannot open: `That to-do's line is gone` | Words, or a disabled item in the menu of several (as Tasks, D43) | One item state |
| D55 | Nothing held | The repeat control refused in silence while an action is out, drawn unchanged (Tasks draws its mark disabled) | One state |
| D52 | Buttons in the row's DOM | Controls laid over the label, placed by a replica of its layout read back from the configuration; fallback: a clear measuring label under a drawing text view | The fallback, one task |
| D59 | The group composed outside `rowMenu`, inline twice | One shared function beside `RowMenu.of`, new shared cases | `RowMenu.of`'s inputs and 18 cases |
| D61 | One host per sheet for the app | `RowSheets`, lifted out of Tasks, Tasks forwarding; an action per send, begun only by the site | Two copies |
| D62 | The workspace on hand | A reader of the day screen's own while a sheet is open, lent the screen's newest index, forgetting on close | A main-actor read per state |
| D63 | Drawn ahead, sent behind | The draft handed over before the sheet opens, editing ended first, a presenting guard meanwhile | A sheet for a predicted to-do |

## 19. Slice 1f: chips, the lists, the formatting bar, moving lines

*As built (1f.3a), for every line number below that has moved (read at `345c512c`; plan 1f.3a, Correction 12, which
says what they say holds): `DayViewController.open(_:)` is `:2022` (cited `:1962`), `openEvent` `:851-865`
(`:832-846`), `BlockCell`'s `Shown` `:55-62` (`:42-50`), `applyWords` `:223-240` (`:191`),
`isUserInteractionEnabled = editable` `:111` (`:76`), the two paths of a row's words
`DocumentViewController.swift:783-788` (`:736-741`), `native-system.md`'s undecided chips `:584` (`:563`),
`LineTextView.words` `:34` (`:77`).*

Written 2026-12-09 against the web as it is (`src/components/page-editor.tsx`, `line-drag.ts`, `src/domain/line-move.ts`,
`date-reading.ts`, `date-chip.ts`, `event-rows.tsx`, `suggestion-menu-placement.ts`, the phone rules of
`src/styles.css`, BlockNote 0.56's suggestion menu) and the app at main after slice 1e.3c (`c069ac1d`). The overview's
row (§1, `:29`) is "`@date` chips drawn and made, the `/` and `@` lists, the formatting bar, drag to move lines";
`native-app.md` §7 (`:208-217`) is the intent: chips as inline attachments, the lists "above the keyboard on the phone
and at the caret on the Mac", the bar as the keyboard's input accessory view, moving lines as the collection view's
own drag and drop, the web's Lift Rule not brought across. What earlier slices left to 1f, each closed or named here:
§10's non-goals (`:363-367`: chips, links, the lists, the bar, styles from the keyboard, moving lines, the phone's
nesting buttons), 1d.1's and 1d.3's chips (`:923`, `:1358`), 1e.2's and 1e.3's non-goals (`:2732`, `:3522-3523`), and
the parity table's rows (`native-parity.md:67`, `:68`, `:70`, `:96`, `:100`). What the outline did not know, read from
the code:

- **The web's phone has no bold or italic button.** The desktop's formatting toolbar (line type, Bold, Italic,
  Underline, Strike, Link, `page-editor.tsx:2311-2323`) is drawn only when not `compact` (`:3020`; `compact` is
  max-width 899 px, `:842`). The phone's bar (`:3102-3120`) is Aa, `+`, outdent, indent, undo, redo, Comment (only
  with words selected), hide keyboard, and an unsaved dot. On a phone no text style can be set; on the desktop they come
  from the toolbar and BlockNote's keys (Mod-B, Mod-I, Mod-U, Mod-Shift-S, Mod-E).
- **Aa is line styles, not text styles**: eight, in order Body, Heading 1, Heading 2, Heading 3, Bullet, Numbered,
  To-do, Quote (`:193-200`), a 4-by-2 panel (`styles.css:1044-1069`). `setStyle` (`:2428-2435`) refuses a role heading,
  the style the line has, and a heading where `canHoldHeading` fails (`:2300-2307`: no parent, no children); To-do goes
  in as `checkListItem` and the page's own pass turns it into a task. A to-do turned into anything else is B42's
  "Removed from tasks" with Undo (`:1227-1234`), which the app does not have (no match for it under `native/`).
- **The web's line drag is touch only.** `useLineHold` returns for any pointer that is not a touch
  (`line-drag.ts:77`); the editor is mounted with `sideMenu={false}` (`page-editor.tsx:3018`). On the desktop no line
  can be dragged at all; F2's six-dot handle (`editor-interaction.md:22`) is not built.
- **What a hold picks up and what the drop does** (`page-editor.tsx:2097-2137`): a heading holds its section
  (`sectionRange`, `editor-document.ts:134-143`), any other line itself with what is nested under it; a long press on
  the line holding the caret is iOS's own (selection, loupe) and the grip beside that line drags it (`:3086-3101`,
  after 6 px of movement; a tap on it selects the line). The editor is made not editable at the hold, so the keyboard
  goes down, and "the keyboard stays down after a drag" (`:2133`). The drop is `moveInTree` (`line-move.ts:10-29`),
  then the notice `Moved '<words>'` with Undo while the document is still the one it describes (`:2126-2131`; toasts
  of 8 s, `:852-855`).
- **`moveInTree` has no rule about headings or depth.** Moved blocks become siblings before or after the target with
  their children; the only refusals are a target inside what is held and a move that changes nothing. A heading can
  land nested. F5a's hint ("Heading with nowhere to go", `editor-interaction.md:26`) is not built.
- **Where a drop lands is geometry over the DOM** (`line-drag.ts:21-45`): the deepest line at the finger's height; a
  line inside a synced block or a database view lands beside that block; below a line that has children means before
  its first child; otherwise before or after by the line's midline. The page autoscrolls within 48 px of an edge, up
  to 8 px a frame (`page-editor.tsx:2116-2120`), not F6's 60 px and a screen a second (`editor-interaction.md:27`).
- **`/` opens at any position**: BlockNote's `handleTextInput` opens a menu when the typed text is its trigger
  (`SuggestionMenu.ts:348-385`), subject to `shouldOpen`, which the app sets to "not composing and not in a to-do row"
  (`page-editor.tsx:3021`). `@` and `[[` have `shouldOpen` false and are opened only by `maybeOpenLinkList`
  (`:1703-1720`): after `@`/`＠` at the line's start or after a character outside `[A-Za-z0-9._%+\-@＠]`, in a
  linkable line (`:192`) or a to-do row, never while composing or pasting, never over a selection.
- **The lists' rows on a phone carry no right label.** `styles.css:217-235` hides the badge at the phone's width and
  makes rows 44 px tall, the list at most `min(380px, 50vh)`; b27 §1 asks for a quiet right label on the `@` list's
  rows (Correction 3).
- **The app draws a chip already, as a picture of its stored words.** `InlineAttributedText.display` turns a token into
  one U+FFFC whose attachment is `InlineTextStorage.token(drawing:maxWidth:)` (`InlineAttributedText.swift:109-140`), a
  `UIGraphicsImageRenderer` bitmap of `InlineText.plain`'s words (`@Nov 20 3pm`), cut at the line's width
  (`InlineTextStorage.swift:47-63`). The token is one UTF-16 unit in Core (`InlineContent.swift:14`, `:45`), so caret
  offsets already agree with the drawing. It is redrawn when the size category or the appearance changes (`BlockCell`'s
  `Shown`, `BlockCell.swift:42-50`).
- **Core cannot insert a token or set a style.** `InlineContent` has `replace(_:with:)` for text (`:58`) and a plain
  run's raw form (`:112`); no insertion of a token and no style toggle. The display already reads `bold`, `italic`,
  `strike`, `code` and `underline` (`InlineAttributedText.swift:89-97`); `LineTextView` sets
  `allowsEditingTextAttributes = false` (`LineTextView.swift:53`), so the system's B/I/U items are not offered.
- **Nothing native reads a date.** `DateMention` has `text(pageDate:)` (the web's `mentionText`) and `timeLabel`; there
  is no `readDate`, `mayRead` (`date-reading.ts:97`, `:117`), `chipLabel`, `pickerLabel` or `relativeDay`
  (`event-rows.tsx:120-136`).
- **The keyboard holder already copies an accessory view.** `takeKeyboard(of:to:)` sets the holder's
  `inputAccessoryView` from the line's (`DocumentViewController.swift:922-941`), but no line has one. Nothing under
  `native/Packages` takes part in drag and drop (no `dragDelegate`, no `UIDragInteraction`).
- **The undo the bar would offer is the line's.** A restructure clears every line's undo
  (`DocumentViewController.swift:1415-1416`, `:1680`); §10.8 (`:640-641`) has no document-wide Undo. The web's undo and
  redo are the editor's history.
- **A to-do's circle and the web's to-do box disagree on the long press.** `line-drag.ts:82` lets a to-do's box pick
  up the line; the app's circle opens the row's actions on a long press (`TodoBlockCell.swift:41-42`).

### 19.1 Goals, non-goals, anti-goals

**Goals.** What the web's phone layout lets Brian do while writing, on every page the app edits:

1. Move a line, or a heading with its section, by holding it and dragging, with Undo.
2. Pick a line's kind from a list after `/` or from `+`, and from Aa.
3. Type `@` and a date in English or Chinese and get a chip; see chips drawn as chips on day and document pages; tap
   one to open its day.
4. Nest and lift a line, undo and redo, and put the keyboard away from buttons above the keyboard.
5. Bold, italic, underline, strike and code from a hardware keyboard, the edit menu and the Mac's menu.
6. Typing as fast as main.

**Non-goals.** `[[`, `【【` and page links (phase 2, D68); the `/` items the app cannot make (Page, Link to page,
Database, Button, Synced block, Smart note, Image, File, CSV); changing a chip's date by tapping it (b27 §5: the web
has none); pasting chips as chips (`page-editor.tsx:601`'s new event ids); Comment (no comments in phase 1); the
unsaved dot (the header's status line says it); turning a to-do into another kind (B42 is not built natively, D90);
several lines picked into one drag; moving lines between pages; a document-wide Undo (§10.8).

**Anti-goals.** A hand-built drag (gesture, preview, autoscroll): the collection view's own (`native-app.md:54`). A
chip whose words the caret can enter. A list that takes the keyboard from the line. A bar or list that covers the line
being typed.

### 19.2 The split

Five sub-slices, each shipping something Brian can use, after one throwaway spike. Ordered so the riskiest mechanism is
settled first and each later slice reuses what the earlier built (revised after the builder check, §19.16).

| | Ships | Tasks | Leaves to the next |
|---|---|---|---|
| Spike | Nothing: a branch thrown away, a verdict and numbers (§19.3) | 1 | Whether D69 to D71 stand, and the chip's tap path |
| **1f.1 Moving lines** | A held line or section dragged to a new place, the drop line, the system's autoscroll, the `Moved` notice and Undo; iPhone and iPad | 10 | The grip is the only control added to a row; no bar, no lists |
| **1f.3a Chips drawn** | Chips drawn as pills on day and document pages, edited or not; a tap opens the chip's day; copy and VoiceOver keep the stored words | 7 | Making a chip |
| **1f.2 The list at the caret, and `/`** | The list host (phone: on the keyboard; iPad and the Mac: at the caret), keys and touch; Core's change of a line's kind; `/` with the kinds the app makes | 9 | `+` has no bar to sit in; `@` not yet |
| **1f.3b `@` and making a chip** | `@` and a date make a chip, in English and Chinese | 7 | Styles and the bar |
| **1f.4 The formatting bar and styles** | The phone's bar (Aa, `+`, outdent, indent, undo, redo, hide keyboard), iPad's shortcuts bar, the Mac's Format menu, ⌘B and the rest | 9 | Nothing of 1f |

The order is the spike, 1f.1, then 1f.2, 1f.3b, 1f.4; 1f.3a needs nothing of 1f.1 or 1f.2 and can run beside 1f.1.
1f.1 goes first because it is the one mechanism with no precedent in the app: a gesture that must coexist with an
editable text view's own long press, a first responder, a redraw that places no caret and the circle's menu. 1f.2 is
next because the list host is the second unknown (key routing while a text view keeps the keyboard and its marked text)
and 1f.3b reuses it. 1f.3a carries Core labels and the drawing, with the tap settled by the spike. 1f.4 is mostly system
controls fed by 1f.2's change of kind and the page's existing keys.

### 19.3 The spike

**The mechanism.** A `UICollectionView` drag (the list's `dragDelegate`, `dragInteractionEnabled = true` on the
iPhone) starting from a row whose cell is covered by an editable `LineTextView` that takes every touch not on a control
(`BlockCell.swift:240-244`), while another row holds the caret and the keyboard; the drop computed by the app (D71), not
by the system's insertion gap.

**What it measures**, on the simulator (Debug) and, by the builder if one is at hand, on an iPhone:

1. Of 20 long presses on a line that does not hold the caret, how many start the list's drag, and how many a text
   selection, a loupe or a text drag instead.
2. Of 20 long presses in the words of the line that holds the caret, how many start a text selection and how many the
   list's drag (expected: all selection).
3. Of 20 presses on a grip (a `UIControl` at the trailing edge of the caret's line), how many start the list's drag.
4. Of 20 long presses on a to-do's circle, how many open its menu and how many start a drag.
5. Whether the keyboard goes down when `itemsForBeginning` ends editing, and whether the system's lift survives the
   cell's text view resigning.
6. The per-update cost of `dropSessionDidUpdate` computing D71's landing over 300 rows, and whether the system's
   autoscroll runs while the proposal's intent is `.unspecified`.
7. Whether the system gives a haptic at the lift on the iPhone (device only).
8. Item 1 again with the keyboard down (no line holds the caret).
9. Items 1 to 3 on the iPad simulator, where a text view's own text drag is on by default: how many presses start a
   text drag instead of the list's.
10. A sync redraw during a drag: `replace(document:in:)` called from the test while an item is held over the list;
    whether the session survives, and whether the landing is read from the new rows (§19.4's redraws).
11. A tap on a chip in an editable text view: whether `textView(_:primaryActionFor:defaultAction:)` is asked for the
    attachment, and, separately, whether the fallback (a tap recogniser on the line asking `textLayoutManager` for the
    character at the point) finds it while the caret stays where it was.

**Pass rule.** 1: 20 of 20 drags; 2: 20 of 20 selections; 3: 20 of 20 drags; 4: 20 of 20 menus; 5: the keyboard down
and the lift drawn; 6: median under 1 ms, and autoscroll seen as a number: with the item held 20 pt from the bottom
edge for 1 s, the content offset moves by at least 200 pt; 8: 20 of 20 drags; 9: 20 of 20 list drags (a text drag
fails it); 10: the session survives and the drop line moves to a row that exists. 7 is recorded, not judged. 11 picks
the tap's path for 1f.3a: the first if it is asked 20 of 20 times, else the fallback if it finds 20 of 20; neither
fails the spike for chips (19.6's taps on a chip are dropped to "a tap in the line puts the caret", recorded). XCUITest's
20 of 20 shows that the mechanism repeats; a hand's own variation (a press that drifts, a thumb at the edge) is a hand
check (§19.12), not shown by it. Any miss in 1 to 6 or 8 to 10 fails the spike. A fail on 1 or 2 means the text view's long press and the list's lift cannot be told apart by place; the
fallback is the grip alone (drawn on the caret's line, as the web, long presses elsewhere left to the text view), at
the cost of the web's "hold any line". A fail on 6's autoscroll means D71's line is given up for
`.insertAtDestinationIndexPath` (the system's gap at the system's index) and an index-to-landing mapping.

### 19.4 Moving lines (1f.1)

**The web.** `line-drag.ts` (400 ms hold, 8 px slop, `navigator.vibrate(10)`, a chip of the words 28 px above the
finger, held lines dimmed to 0.35, `:47`, `:100`), `page-editor.tsx:2097-2139` (what is held, the label cut to 40
characters with ` · N lines`, the editor not editable while held, autoscroll, the drop, the notice), the grip
(`:3086-3101`), `moveInTree`, `sectionRange`.

**Native.** The list's own drag and drop. `collectionView(_:itemsForBeginning:at:)` returns one item when the press is
on a row that does not hold the caret, or on the grip of the row that does; none in the words of the caret's line, on
a control, on a guest row, a separator or a placeholder row, on a page he cannot edit, or while an action is out. The
item's `localObject` is what is held: for a top-level heading, the ids of the sibling range that
`DraftPlanning.section(startingAt:in:)` gives (`DraftPlanning.swift:55-59`, internal to Core, an index range over one
level's blocks, a port of `sectionRange`), reached through a new public `EditablePage.held(by:)` that returns the ids;
for a nested heading or any other line, the line itself (its nested lines go with it as its children). The item's
`NSItemProvider` is empty: the drag carries no text and is refused by every other app and by the line text views
(`dropInteraction`'s `canHandle` asks for the local context). At the lift a composition is committed and editing ended
(the web's `isEditable = false`); the held rows other than the lifted one are dimmed to 0.35. `dropSessionDidUpdate`
computes the landing (D71) and moves one 2-pt drop line in the system tint, inset to the landing's depth on the
leading side (the trailing side in a right-to-left layout; `styles.css:954` is the web's).
*As built (1f.1): a separator and a placeholder row lift as any line does (plan 1f.1, Correction 1).*

The drop does not go through `restructure` (`DocumentViewController.swift:1393`): that needs the line a key was
pressed in and ends in `place(caretIn:)`, whose `becomeFirstResponder` (`:1715`) would bring the keyboard back. A new
path, `moveHeld(_:to:)`, sets `editedPage` to the page `EditablePage.move(_:to:)` (new, public, a port of
`moveInTree`) answers, calls `redraw(pageID:pageDate:in:)`, calls `report()` (which saves by `save-editor` as any
edit), places no caret, and then calls `onMoved?(label, before, after)` (D73). It hands the item to
`coordinator.drop(_:toItemAt:)` at the moved row's new index. `itemsForAddingTo` returns none.

**Rows that are not lines.** A guest (`GuestRow`, placed `after` a line or in the place of an empty one,
`GuestRow.swift:42`, `:53`; listed by `ListItem.items`, `DocumentViewController.swift:754`) is drawn by the host, not
held in the page: it does not start a drag, and the landing reads only line rows, so a drop between a line and its
guests lands after the line and the guests are placed again by the host's next hand-over (D92). A guest goes with its
line only by its `Place` naming the line. Separators drag like lines (a divider is a block); a placeholder row does
not (it is no block). *As built (1f.1): a placeholder row is a block, lifts, and is a landing before or after it
(plan 1f.1, Correction 1).*

**Redraws during a drag.** At the lift the line resigns; `lineDidEndEditing` may schedule `hideLinesTheCaretLeft`
(`:1444`) for the next turn, which redraws the list under the held item; the rows' frames are cached after that redraw,
not at the lift. A sync's `replace(document:in:)` mid-drag redraws too: the cache is dropped and read again at the next
`dropSessionDidUpdate`. If what is held is no longer in the page at the drop (a held row deleted elsewhere), `move`
answers nil, the drop is refused (the system's cancel animation home), nothing is saved and no notice shows (D93).
*As built (1f.1): no frames are cached; the rows' frames are read live at every update and at the drop, under 1 ms on
300 rows (plan 1f.1, Decisions, Task 8). As measured: the refused drop does not fly home, the preview shrinks and fades
where the finger let go (plan 1f.1, Correction 12; the note under D93).*

**Differences, and why.**

- *The lift's preview is the system's* (the cell, lifted), not the web's chip of words 28 px above the finger: the
  anti-goal. A heading's section lifts its heading row with the other rows dimmed; ` · N lines` is in VoiceOver's
  announcement, not under the finger (D72).
- *The system's lift timing*, not 400 ms and 8 px: the collection view's drag exposes no delay. To measure in the
  spike.
- *The grip needs the same press as a line*, where the web's grip moves after 6 px with no hold. A grip that moves at
  once needs its own `UIDragInteraction`; that is the fallback if spike item 3 shows the press too slow to be the grip's
  point. Not determined; what would determine it: Brian's first try.
- *The grip's place.* A 28-by-44 `UIControl` on the cell (so `hitTest`, `BlockCell.swift:240-244`, leaves it its touch),
  at the trailing margin, centred on the caret's first line. The words' trailing edge (`pinWords`, `:215`, the content's
  trailing margin) moves in by the grip's width on the caret's line only, a constraint's constant changed at focus,
  which rewraps that line once when the caret enters it (measured under M1). On a reference row the plan button
  (`TodoBlockCell.swift:560-584`, shown when `RowFacts.planForToday`, at the same margin, `:612`) keeps its place; when
  both show, the grip goes leading of it and the words make room for both. *As built (1f.1): the grip takes no room;
  no constraint changes and no row grows or rewraps when the caret enters it, and where the row's trailing margin
  does not hold it, it lies over the words' last points, as the web's (plan 1f.1, Correction 2).*
- *Autoscroll is the system's*, not 48 px and 8 px a frame (spike item 6).
- *Haptic*: the system's at the lift if the iPhone gives one; otherwise `UIImpactFeedbackGenerator(style: .light)` at
  the lift, as the day screen's tick (`DayViewController.swift:198`). To measure on a device (spike item 7).
- *No drag on the Mac* (D76), as the web's desktop.
- *A to-do's circle keeps its long press* for the row's actions (D70).

**VoiceOver.** The list's drag is reachable from the rotor's drag items (the system's, given by the drag delegate);
the lift announces "Moving <words>, N lines"; the drop announces the notice. *As built (1f.1): the lift announces the
web's drag chip, `heldLabel` (plan 1f.1, Correction 4). No VoiceOver drag is built or verified: VoiceOver reads the
grip as a button with no action, and has no way to move a line in 1f.1 (§19.12).*
**Dynamic Type.** The drop line's inset
follows the row's indentation at the size.

### 19.5 The list at the caret (1f.2)

**The web.** BlockNote's `SuggestionMenuController` per trigger (`page-editor.tsx:3021-3077`), placed by
`suggestion-menu-placement.ts` (at the caret, below unless under 300 px of room, clear of the phone bar, at most 600
tall), 280 px wide, phone rows 44 px tall, at most `min(380px, 50vh)` (`styles.css:217-235`). Arrow keys move, Enter
picks unless composing, Escape closes and keeps the text; it hides when the selection is not empty, the block changes,
or the caret goes before the trigger (`SuggestionMenu.ts:316-334`); it closes once more than 3 characters are typed past
the last query that had items (`useCloseSuggestionMenuNoItems.ts`). Every item stays in the list and it scrolls past
about 8 rows (F13; `page-editor.tsx:3022`, titles only).

**Native.** One `CaretList` view owned by `DocumentViewController`, never first responder: a `UICollectionView` list of
system list cells (title, an optional secondary text on the trailing side), fed by a pure Core function per trigger
(`SlashList.items(query:onDayPage:)`, `DateList.items(query:anchor:composing:)`). The line keeps the keyboard and its
marked text.

*As built (1f.2): the `/` list's function is `SlashList.items(query:)`, with no page argument (plan 1f.2, Correction 2).*

*As built (1f.3b): the `@` list's function is `DateList.items(query:today:pageDate:composing:)`: the web's `dateItems`
reads both the page's date and today, so the anchor (`pageDate ?? today`) is not an argument of its own (plan 1f.3b,
Correction 1); today is the account's day, never the device's (Correction 6). The `@` list is on the same host
(`CaretList`, `showCaretList`) and the same placement as `/`; opening one list closes the other (Ruling 10). A date row
is measured as itself, as a `/` row is, and the measured heights are one store capped at 256 entries (forgotten whole
past it); one measuring list is kept while a list is shown and dropped when it is hidden. This replaced the plan's
single sizing row (Ruling 7), which measured inexact (controller's rulings P18 and P19). So the first `@` of a page pays
one list build, 2.7 to 4.3 ms in a Debug build, as the first `/` pays its own (P20).*

*Its host.* `DocumentViewController.view` is the collection view (`loadView`, `:473`), so the list is a subview of the
collection view laid out against its `frameLayoutGuide` (so it does not scroll with the rows) and its
`keyboardLayoutGuide`, as `keyboardEdge` already is (`:478-487`); the document view controller owns and lays it out,
and keeps it in front of the cells when the list adds subviews.

*As built (1f.2): `loadView` had moved to `DocumentViewController.swift:518` (read at `780df7fe`; plan 1f.2, Correction
11). The panel is laid out in the list's content coordinates, so it moves with its line as the page scrolls and is
placed again at each scroll (Correction 14); the keyboard's top is read from `keyboardLayoutGuide` at each placement.
The host is made at the first `/` he types, never before it (Ruling 14, kept by the controller's ruling R19 when M2 was
missed). The panel's touches are its own: the page's tap under the last line and the row drag refuse a point on it.*

*Keys.* Return comes by two ways and both are routed: the software and hardware Return reach
`textView(_:shouldChangeTextIn:)` first (`line(_:shouldReplace:with:)`, `:1309-1314`), which calls
`line(_:didPress: .returnKey)` when nothing is marked; `insertText` (`LineTextView.swift:163`) handles a Return only to
commit marked text. So the pick is at the top of `line(_:didPress:)`: with a list open, `.returnKey` picks the
highlighted row instead of `pageTakes`. ↑ and ↓ go to the list from `LineTextView`'s key commands (`:296-308`) only
when nothing is marked; while text is marked they stay with the input method's candidates. Escape is a key command
added while a list is open.

*As built (1f.2): Return picks, ↑ and ↓ move the highlight, Escape closes; while text is marked those keys are the
input method's and the Escape command is not offered at all. With nothing listed the list is hidden, not closed, and
Return and the arrows are the line's (plan 1f.2, Ruling 3). A redraw with the same query keeps the highlight he arrowed
to; a new query puts it back on the first row he can pick (Ruling 6). Return picks also with the `/`'s line scrolled
out of view, as the web's menu picks on Enter wherever the page is scrolled (R26, the fix wave).*

*Triggers.* A trigger is looked for after a change the line reports as typed (`lineTextDidChange`, `:1323`) and
never after a paste, a drop or a commit made from outside: `LineTextView.replaceSoon` (`:125`, paste) and `flatten`
(`DocumentViewController.swift:1674`) set a flag,
`changeIsPasted`, read and cleared by the trigger check (the web's `pastingNow`, `page-editor.tsx:550`). While text is
marked no list opens (`/` and `@` committed by pinyin open once the composition commits, when the character before the
caret is the trigger; the web's `composing` gate, `:3021`, `:1704`); a list already open stays and shows the web's
"keep typing" row for `@`.

*As built (1f.2): the trigger is read from the change the line just took, never from the characters before the caret:
the words inserted are exactly `/`, or a composition ends with `/` (plan 1f.2, Correction 4, Ruling 7). Only his typed
`/` opens the list: not a paste (the flag is set around the plain `super.paste` too, Correction 5), a cleaned drop,
marked text, an undo or a redo. A dropped lone `/` that needs no cleaning does open it (no hook exists around the
system's drop): an accepted difference. The line numbers above had moved (Correction 11). `changeIsPasted` is not
cleared by the trigger check: it is set for the length of a paste or a cleaned drop (`whilePasting`), which puts it back
as it found it, and the trigger check only reads it (the fix wave).*

*As built (1f.3b): `@` (or `＠`) opens the date list when typed at a line's start or after anything but a word
character (`A`–`Z`, `a`–`z`, `0`–`9`, `.`, `_`, `%`, `+`, `-`, `@`, `＠`), in every line the app edits, a to-do included
(plan 1f.3b, Ruling 1). While text is marked no list opens, and an open one shows `Keep typing a date` alone (Ruling 3).
§19 named one more rule of the web's: after a composition, a line ending in `@word` that reads, or may still read, as a
date opens the list over that word (`reopenDateListAfterComposition`). It is ported (Correction 7, Ruling 11) and follows
the web's expression exactly: `@a@b` reopens nothing (the plan's case was wrong; controller's ruling P13). It does not
run while the `/` list is open, and a redraw with the date list open reads its rows again (P17). Once the query cannot
become a date the list closes and the words stay (Ruling 2).*

- **Horizontally compact (the phone, and iPad in Slide Over or a narrow split).** The list sits on the keyboard: pinned
  to `keyboardLayoutGuide`'s top (the bar is part of the keyboard's frame once 1f.4 adds it, so the list is above it),
  across the readable width, rows of the system's height (44 pt at the default size), at most 4.5 rows. Its height is
  also at most the room between the keyboard's top and the caret line's bottom plus one row's margin, and at least
  1.5 rows: in landscape on the smallest phone (iPhone SE, about 120 pt above the keyboard and bar) that is 1.5 rows,
  scrolling. `followKeyboard` (`:1865`) adds the list's height to the bottom inset so `revealCaret` (`:1879`) keeps
  the caret's line above it; the list never covers that line.
  *As built (1f.2): overruled by the controller (plan 1f.2, Correction 13): on the phone too the list is the web's
  panel at the `/`, never a strip on the keyboard; nothing joins the bottom inset, and `followKeyboard` and
  `revealCaret` are unchanged. The rows are the system's list rows, 52 pt at the default size, not 44 (measured;
  Correction 9, ruled R10); on the phone the panel shows about seven of the nine and scrolls. The web's caps stay:
  `min(280, width - 40)` wide, at most `min(380, half the visible height)` tall (Correction 15). It may cover lines near
  the `/`, never the `/`'s own line, and stays at least 10 pt clear of it and of the keyboard (measured on the
  simulator). It keeps 10 pt from the screen's left and right edges whenever it fits (plan 1f.2, R21; the web's
  `shift()` keeps none), and when it opens with more rows than it shows its scroll indicators are flashed once (R22).*
- **Horizontally regular (iPad, the Mac).** The list floats at the caret's rect, 280 pt wide, below the caret unless
  under 300 pt of room (the web's rule), at most 8 rows, in the system's popover material and shadow; it follows the
  caret's rect after each keystroke and after `revealCaret`'s own scroll (`:1333`, `:1879-1890`, which scrolls while he
  types), and closes only on a scroll he makes (`scrollViewWillBeginDragging`). With iPad's floating keyboard the
  keyboard guide does not cover the list, which is placed by the caret alone.
  *As built (1f.2): the same panel at every width, 280 pt wide and at most 420 tall from 900 pt wide (plan 1f.2,
  Correction 15). It is placed against the words from the `/` to the caret, not the caret, so it does not slide with
  each letter (Correction 7); no scroll closes it, his or the page's (Correction 14). It keeps 10 pt from the window's
  left and right edges whenever it fits (R21), and flashes its scroll indicators once when it opens with rows hidden
  (R22). Its own list never answers a tap on the status bar, so that tap still scrolls the page to its top while the
  panel shows (the fix wave). iPad and the Mac are his hand checks.*
- **Which form where.** The list follows the size class (a trait change while it is open moves it); the bar follows the
  device (§19.7): an iPhone has the accessory bar, an iPad the shortcuts bar in every size class.
  *As built (1f.2): one placement, the web's, at every width; the size class changes only its figures, and a trait
  change places it again (plan 1f.2, Correction 13, Ruling 17).*

**Differences, and why.** On the phone the list is a strip on the keyboard, not at the caret: the intent
(`native-app.md:210-211`) and the thumb's reach, and the caret's line is never covered. It is not a presented
`UIPopoverPresentationController`: a presentation becomes the target of key commands and dismisses on the next touch in
the text, while the list must let him keep typing (D77). Not determined: whether a popover with `passthroughViews`
would keep the line's hardware keys on iPad; what would determine it: one hosted test sending a key with a popover up.

*As built (1f.2): overruled (plan 1f.2, Correction 13): on the phone the list is at the `/`, as the web's phone menu is.
D77's other half stands: a view the document owns, never first responder, not a presentation.*

**VoiceOver.** On open the count is announced ("9 choices"); each row is an element with its title, its badge as the
value; the line keeps the focus, the rows follow it in order; a double-tap on a row picks it. **Dynamic Type.** Rows
grow with the size; at the accessibility sizes the phone shows 2.5 rows and iPad's list grows to 360 pt wide.

*As built (1f.2): VoiceOver hears `9 choices` once, at open (`1 choice` for one; plan 1f.2, Ruling 15); each row is a
button with its title, not enabled when refused, selected while highlighted; a `/` row has no badge and no value
(Correction 12). The order is the system's, by frame (measured: a panel above the line is read before the rows it
covers), so the line holding the `/` offers each pickable row as a custom action while the list is open (ruled R18).
At the accessibility sizes the panel is `min(360, width - 40)` wide at every width and its height cap is at least 2.5
rows, still within half the visible height on the phone (Correction 15). `Numbered List` wraps from AX3 at 280 wide, so
the panel's height comes from the rows as laid out.*

*As built (1f.3b): the `@` list announces `4 choices` at open, counting the date rows (`1 choice` for one), or `Keep
typing a date` when it opens on the hint alone (plan 1f.3b, Ruling 9). A date row's badge exists only at regular width,
from 900 points (Correction 10), and is then its value. The hint row is the system's subtitle cell drawn disabled, read
as static text with its subtitle as the value, never highlighted (Ruling 4). While the list is open the line offers each
date row as a custom action named by its title, and keeps the same action objects while the rows stay the same (R18,
Ruling 15). At the largest text size, in a 390-point window, a date title wraps to two lines in the 350-point panel
(160.67 points a row), so the phone's panel, capped at 380 points, shows about 2.4 date rows and scrolls. 1f.2's floor
of 2.5 one-line rows is met, and no title is cut (controller's ruling P23). On the iPhone 17 (402 points) the panel is
360 wide and each title fits one line (93.33 points a row): three whole rows and part of a fourth show above a line
near the keyboard (seen in `tests/evidence/native-phase-1f3b/`).*

**The `/` list.** In the web's order (`:3021-3073`), only what the app makes (D79): Task (`todo`, `task`, `任务`), then
the suggested Bullet List and Heading 2, then Heading 1, Heading 3, Quote, Numbered List, Body (`p`, `paragraph`,
`body`, `text`, `正文`), Separator (`divider`, `hr`, `line`, `horizontal rule`, `separator`, `---`, `分隔线`), with
BlockNote's aliases for the rest (`core/src/i18n/locales/en.ts:3-99`, `:173-177`; the app's at `page-editor.tsx:183-190`).
Titles only. Filter: a case-insensitive substring of the title or any alias (`getDefaultSlashMenuItems.ts:288-299`).
Picking first removes the `/` and the query typed after it (BlockNote's `clearQuery`, `SuggestionMenu.ts:129-141`,
called by `SuggestionMenuWrapper.tsx:40` before an item runs), then replaces the line when it is empty, else inserts
after (`getDefaultSlashMenuItems.ts:58-96`); Task makes `NewBlock.make(.todo, …)` (`NewBlock.swift:6`, `:17`) with
the page's role and plan date (`:63`); Separator follows the web's `insertSeparator`. Opens on `/` typed at any
position, not while composing, not in a to-do row; from `+` on the bar (§19.7).

*As built (1f.2): it opens on a `/` he types (plan 1f.2, Correction 4), never on one pasted or put back by an undo or a
redo; `+` is 1f.4's. A heading row is refused (drawn disabled) also where the pick would insert it after a nested line
(Correction 8).*

*Core's change of kind, built in 1f.2.* The only code that changes a line's kind is inside the private
`applyShortcut` (`EditablePage+Shortcuts.swift:15-38`: `NewBlock.make`, the colours and alignment kept, the content
set). 1f.2 lifts it into a public `EditablePage.setKind(_:of:)`, used by the shortcut, `/` and Aa, returning nil when
the change is refused: a to-do turned into anything else (D90), a role heading, the kind the line has, and a heading
where `canHoldHeading` fails (the line has a parent or children), for `/` as for Aa (D94). Core has no
`canHoldHeading` today (no match under `native/`; `indent` refuses only a heading's nesting,
`EditablePage+Nesting.swift:13`): it is ported from the web's Aa (`page-editor.tsx:2300-2307`) into `setKind`. The
typed `# ` keeps the web's input rule, which does not check. `/` Task on a non-empty line inserts a new to-do after it,
which is not a change of kind.

*As built (1f.2): no heading is refused for a role: the web's `isRoleHeading` is always false (plan 1f.2, Correction
1).*

### 19.6 `@` and date chips (1f.3a drawn, 1f.3b made)

**The web.** The inline spec `dateMention` (`page-editor.tsx:176-179`; props `eventId`, `date`, `time`; no content),
stored as `{"type":"dateMention","props":{"eventId":"e1","date":"2026-11-20","time":"15:00"}}`, `time` `""` for none.
The list, `dateItems` (`:1775-1789`): the anchor is the page's date, or today on a document; while composing, one
"keep typing" row; an empty query gives the anchor and the next three days with `relativeDay` badges; a reading gives
one row, `pickerLabel` with `rowTime` or `All day`; a prefix of a reading (`mayRead`) gives the hint "Keep typing a
date" (subtext `Nov 20 · Fri · 3pm`), on which Return is an ordinary Return; anything else closes the list and leaves
the text. It reopens after a composition when `@word` reads (`:1727-1747`). `chooseDate` (`:1807-1828`): the used part
of the query becomes a chip with a fresh `crypto.randomUUID()` and `time ?? ''`; the unused rest stays as text after
it; a space follows unless the next character is whitespace; one undo step. The chip drawn: `chipLabel`
(`event-rows.tsx:129-136`: `Today`, `Tomorrow`, else `Thu, Nov 20`, the year when off the page's or today's year, then
` · 3 PM`), a `page-ref date-ref` pill with a calendar icon (`:140-150`, `styles.css:916-918`), never wrapping
(`:1783`); a tap opens `/day/$date`.

**Native, Core.** `DateReading` ports `readDate` and `mayRead` whole: today/tod, tomorrow/tmrw/tmr, 今天, 明天, 周X,
English weekdays (the coming one, today included), ISO, 11月20日/号, M/D(/YYYY), month names, `20 Nov`, then a time
after a space or comma; a time alone is the anchor's day; a leading space reads nothing; `nextMonthDay` looks four years
ahead (`date-reading.ts:46-129`). `DateLabels` ports `chipLabel`, `pickerLabel` and `relativeDay`.
`InlineContent.insertToken(_:replacing:)` (new) replaces a range of units with one token and returns the caret after
it; `DateChip.make(date:time:eventId:)` builds the token's JSON in the web's key order. The event id is
`UUID().uuidString.lowercased()`, the web's form.

*As built (1f.3b): `insertToken(_:replacing:followedBy:)` (plan 1f.3b, Correction 5) takes the words written after the
chip too. They are a plain run, joined only to a plain run after it, as the web's `schema.text(after)` is. It returns the
caret after them. `DateChip.tail` gives those words (the unread rest, then a space unless white space follows);
`InlineContent.makeDateChip` and `EditablePage.makeDateChip(in:replacing:reading:eventId:)` make the chip in a line. The
chip is written exactly as the web's `withDateChip` writes it, held by `chips/made.json`, whose shapes the controller
measured from the web editor first (Correction 4). The list reads against the page's date, or the account's today on a
page with no date, not the device's day (Correction 6). The event id is made at the pick (Ruling 13). DateReading reads
nothing for a year outside 1000 to 9999, where the web writes a malformed date (controller's ruling P10), and `@下周一`
reads nothing, as on the web (Ruling 12).*

**Native, which rows (1f.3a).** Pills are drawn on day pages and document pages, edited or not (D95). Two paths make a
row's words (`DocumentViewController.swift:736-741`): an edited row by `InlineAttributedText.make(InlineContent, …)`,
which marks each token with `InlineToken`; a row only shown by `make(JSONValue, …)` (`InlineAttributedText.swift:23`),
which reads a chip as plain words and marks nothing. 1f.3a makes the JSON path mark a `dateMention` the same way (an
`InlineToken` carrying the item), so `BlockCell.display` draws both with the pill. Tasks and Calendar rows (`TaskRowView`,
the calendar's rows) keep plain words in 1f.
*As built (1f.3a): pills are drawn on day pages only; the app draws no document page in phase 1 (plan 1f.3a,
Correction 2). The JSON path marks a chip as a token, so a row only shown would draw the same pill, but no live page in
the app shows such a row: every live page is edited (Correction 1).*

**Native, drawing.** The chip stays one attachment character (D80); its image becomes a pill: the `calendar` symbol and
`chipLabel`'s words in the line's font at the size category, a tertiary fill, the secondary label colour, a 4-pt radius,
drawn by `UIGraphicsImageRenderer` as today, cut with an ellipsis at the line's width (as now). Images are cached by
(words, font, scale, appearance, width), so a configure that changes none of them draws nothing. `Shown` gains the day
(`BlockCell.swift:42-50`), so `Today` and `Tomorrow` redraw when the day turns, at the screen's existing day change.
*As built (1f.3a): the pill's words are the line's ink (the run's own font, colour and strike), and only the `calendar`
symbol is in the secondary label colour (plan 1f.3a, Correction 7, Ruling 3). A finished to-do's pill has its label
struck once: the attachment's character carries no strike of its own, so neither the symbol nor the fill is struck
(Decisions, Task 5). The pill's height is the font's line height (ascender less descender) rounded down to the pixel,
with no padding above or below (Ruling 3; Decisions, Task 5). The kept images' key also holds the words' colour, the
strike, the underline, the contrast setting and the writing direction, and the drawn size in pixels in place of the
width (Correction 8; Decisions, Task 5). `Shown` does not gain the day: each chip's face, its label read against today,
is part of the row's words, so a new day redraws the rows whose labels changed (Correction 3).*

**Drawn words and stored words.** Today one string, `InlineTextStorage.tokenWords`, is both what the attachment draws
and what `pasteboardWords` copies (`LineTextView.swift:218-229`), and the line's `words` (`:77`) feed VoiceOver. They
part (D96): the attachment draws `chipLabel`; `tokenWords` stays the stored words, `mentionText` (`@Nov 20 3pm`, the
web's copy text, `page-editor.tsx:178`), so copy, cut and VoiceOver are unchanged.
*As built (1f.3a): copy and cut are unchanged; VoiceOver is not: a line's value, and a to-do's circle, read each chip
as its pill's words, as the web's chip is a link whose text is its label (plan 1f.3a, Correction 5). The web's copy
passes no page date and always carries the year; the app's copy reads the line's page date, as before (Correction 6).
His selection holding a chip (or a page reference) is dragged as copy carries it: one item, its stored words as plain
text, never the attachment (plan 1f.3a, "The fix wave", A1).*

**Caret and deletion.** The caret stands before or after the chip, never in it (one unit). Backspace after it removes it
whole (already, through `replace`); a selection over it copies `@Nov 20 3pm`. The attachment's bounds put its baseline
on the words' (from the font's descender), so the caret beside it is the line's height.

**The line's undo after a chip is made (1f.3b).** Making a chip goes through the page and `redrawLine`
(`DocumentViewController.swift:1665-1670`), which sets new text while the text view's undo stack still holds the typed
`@tomorrow`; undoing it would replay stale ranges. The stack is cleared after the chip, as `flatten` does (`:1680`)
(D97). The cost: Undo does not give back `@tomorrow` as the web's one step does (`page-editor.tsx:1810-1812`);
Backspace removes the chip and he types the words again. A registered undo that restores `@query` through the page
was weighed and left out: the text view's earlier entries would sit on text the page rewrote. The same clear follows a
style toggle (1f.4) and a change of kind (as `restructure` already clears, `:1415-1416`).

*As built (1f.3b): as written. A pick (a tap, Return on the highlighted row, or VoiceOver's action) commits his
composition first, reads the row again from the line's words, and makes the chip through the page. The chip is drawn by
the line's own redraw (`redrawLine`), not `restructure` (plan 1f.3b, Correction 12, Ruling 8). Then the caret goes after
the chip and its words, the line's undo is emptied (D97), and one change is reported. The step "the configuration applied
at once" needed no call of its own: `redrawLine` already applies it in the same turn (plan 1f.3b, Decisions, Task 5).
Return with only the hint shown closes the list and is the line's Return (Ruling 4). Undo after a chip does not give back
`@tomorrow` (Task 10's hand check).*

**The tap.** A tap on the chip opens its day through the host (`DayViewController.open(_:)`, `:1962`), a composition
committed and editing ended first, as `openEvent` (`:832-846`), via a new `onDateTapped?(LocalDate)`. On an edited row
the spike (§19.3, item 11) picks the path: the text view's text-item API (`textView(_:primaryActionFor:defaultAction:)`
with a `.textAttachment` item), or a tap recogniser on the line that asks `textLayoutManager` for the character at the
point. On a row only shown, the text view takes no touch (`isUserInteractionEnabled = editable`, `BlockCell.swift:76`);
the cell gets it, and a tap recogniser on `LineBlockCell`, installed only while the words hold a token and the row is not
editable, converts the point into the line's coordinates and asks the same layout manager (which lays the words out
whether or not they take touches) for the attachment's frame; outside it the tap goes on to the row as today.
*As built (1f.3a): the edited row's tap goes through the text-item API. The recogniser for a row only shown is not
built, as no live page shows such a row (Correction 1). A tap on a chip of the day shown does nothing (Ruling 1), nor
does one while an action is out or a sheet is up or coming (Ruling 5). A date chip's pill starts no drag of its own, so a long press on a pill in a line
without the caret lifts the row as from its words; a still long press on a pill in the caret's own line opens its day
as a tap does; a long press on a pill shows no menu (Decisions, Task 7, measured against Ruling 6).*

**VoiceOver.** The line's value stays `words` (`LineTextView.swift:63-66`), which speak a chip as its stored words: "at
Nov 20 3pm" as VoiceOver reads `@Nov 20 3pm`. The chip is not its own element (the web's is not either).
*As built (1f.3a): the line's value reads each chip as its pill's words (`Tomorrow · 3 PM Call Sam`), not its stored
words (plan 1f.3a, Correction 5); a custom action on the line, one per day its chips name and named by the day
(`Thu, Nov 20`), opens it (Ruling 2). A chip of the day the page shows gives no action, as its tap opens nothing
(plan 1f.3a, "The fix wave", A3).*

**Dynamic Type.** The pill is drawn at the line's font and redrawn on a size change; at AX5 a chip wider than the line
is cut, as now.

**Differences, and why.** The phone's `@` rows carry no right label, as `styles.css:217-235` (D83); iPad and the Mac
show it. "Composing" is `markedTextRange != nil`. **Right to left.** The pill draws the symbol on the leading side of
its words in the line's writing direction.

*As built (1f.3b): the badge follows the web's width rule, not the device: it shows when the visible width is at least
900 points (`CaretListPlacement.wideFrom`), as the web hides it under 900 px (plan 1f.3b, Correction 10). So an iPad in
portrait (834 points) shows none, as the web there does; an iPad in landscape and the Mac show it.*

### 19.7 The formatting bar and styles (1f.4)

**The web.** `page-editor.tsx:3102-3120`, read above.

**Native, phone.** `LineTextView.inputAccessoryView` is one `UIToolbar` shared by every line (the holder copies it,
`DocumentViewController.swift:941`): **Aa** (a bar item with a `UIMenu` of the eight line styles, the line's own
checked, the rest disabled where `setKind` would refuse), **`+`** (the `/` list at the caret; disabled in a to-do row,
D98), a space, **outdent** and **indent**, a space, **undo** and **redo** (the line's `undoManager`, D88), a space,
**hide keyboard** (`endEditing`). Outdent and indent run `pageTakes(.shiftTab)` and `pageTakes(.tab)`
(`DocumentViewController.swift:1348`). `indent` and `unindent` are internal to Core and change the page
(`EditablePage+Nesting.swift:8`, `:25`), so their enabled state asks the public `press(_:at:)` (`EditablePage.swift:68`)
on a copy of the page at each caret move and keeps whether it answered a caret; the copy is a value, its cost under
M10.

*As built (1f.4): the accessory is a plain view holding the toolbar, which UIKit's keyboard otherwise answered with a
layout feedback loop (plan 1f.4, Decisions, Task 7's fix round). The row facts (Aa's style, whether `+` may open,
`press` asked on a copy) are read when the caret enters another row and after every redraw, not at each caret move
(Correction 3). Aa's line's own style is checked and stays on, doing nothing (Ruling 4); `+` is also off over a
selection (Ruling 2). The seven items stand in the system's glass capsules at the medium symbol scale, and the bar's
layout follows the width (the Dynamic Type note below).*

The web's `+` calls `openSuggestionMenu('/')` (`page-editor.tsx:3105`), which opens programmatically and does not ask
`shouldOpen` (`:3075`'s comment), so on the web `+` opens in a to-do row and a pick turns the to-do (B42). The app
disables `+` in a to-do row (D98). The web's `+` inserts no `/` (the call without `deleteTriggerCharacter` decorates the
whole block, `SuggestionMenu.ts:228`, `:397-410`); the app's `+` inserts none either, and the list's query starts empty
at the caret.

While the keyboard holder holds the keyboard (`takeKeyboard`, `:941`, which gives it the same bar) no line is first
responder; the bar's items act on `focusedLine` and do nothing without one. The hold begins and ends within one
restructure on the main actor, so no tap arrives in it.

Symbols `textformat`, `plus`, `decrease.indent`, `increase.indent`, `arrow.uturn.backward`, `arrow.uturn.forward`, `keyboard.chevron.compact.down`;
plain bar items, each labelled as the web (`Line style`, `Insert block`, `Outdent`, `Indent`, `Undo`, `Redo`, `Hide
keyboard`).

**Native, iPad.** No accessory view: the same items in the line's `inputAssistantItem` groups (leading: Aa, `+`;
trailing: outdent, indent), the system's shortcuts bar, which with a hardware keyboard becomes the floating bar the
system draws; undo and redo are already the system's there. **The Mac.** No bar; a Format menu (`UIMenuBuilder`) with
the eight line styles and the five text styles, each with its key.

*As built (1f.4): iPad's groups are added beside the system's own, which stay (Ruling 9), and are placed on the line
before it takes the keyboard (`textViewShouldBeginEditing`), then moved to the keyboard holder and back with the
keyboard (plan 1f.4, Decisions, Task 9's fix round). The Mac's Format menu replaces the system's Font and Text
submenus (Ruling 13); Strike and Code carry no key there (below).*

**Keys** (hardware keyboard, every device): ⌘B, ⌘I, ⌘U, ⇧⌘S, ⌘E toggle bold, italic, underline, strike, code on the
selection (BlockNote's keys); ⌥⌘1, ⌥⌘2, ⌥⌘3 headings, ⇧⌘7 numbered, ⇧⌘8 bullet, ⇧⌘9 to-do (BlockNote's check list,
which the web turns into a task), ⌥⌘0 body (BlockNote's block keys), by `setKind`'s rules. Bold, italic and underline
are not new key commands: the system already binds ⌘B, ⌘I, ⌘U to `toggleBoldface(_:)`, `toggleItalics(_:)`,
`toggleUnderline(_:)` (in Catalyst's default Format menu, and on iPad's keyboard), so `LineTextView` overrides those
three actions to go through Core and answers `canPerformAction` for them over a non-empty selection although
`allowsEditingTextAttributes` stays false (D89). Strike and code are key commands of its own. On the Mac ⌘E is the
system's Use Selection for Find, and ⇧⌘S may be bound by the default menus: on the Mac code has no key (the Format
menu's item only), and strike keeps ⇧⌘S unless the build finds it taken, then it too has none (D99). The system's
bindings are "to verify on the Mac build" in 1f.4's first task that touches keys. The edit menu over a selection gains
strike and code beside the system's B/I/U (`editMenu(for:suggestedActions:)`).

*As built (1f.4): Quote has a key, ⌥⌘Q (Correction 2), free on the Mac. The Mac build's menus bind ⇧⌘S to Duplicate
and ⌘E to Use Selection for Find, so neither strike nor code has a key there (plan 1f.4, Decisions, Tasks 5 and 6).
The edit menu is the lines' delegate's `textView(_:editMenuForTextIn:suggestedActions:)` (Correction 1): Strike and
Code join the system's Bold, Italic and Underline in its Format group, as `UIAction`s calling the line's own actions.*

**Differences, and why.** Aa is a menu, not a 4-by-2 panel: a system control, nothing lost. No Comment and no unsaved
dot (non-goals). A style key with an empty selection does nothing, where the web toggles a stored mark for the next
words (D89).

**VoiceOver.** Each item is labelled; a disabled item says so. **Dynamic Type.** The bar's symbols follow the
system's bar sizing; at the accessibility sizes a long press on an item shows the system's large-content viewer.

*As built (1f.4): the large-content viewer is the system's own. One of ours was built (plan 1f.4, Task 9) and removed in
Task 9's fix round: with the whole app at an accessibility size the system shows its own from each item's title and
image, and ours took Aa's lift without opening its menu; no `largeContentSizeImage` is set (with it the system drew
the symbol small). The bar does not follow the text size, overruling "the bar's symbols follow the system's bar
sizing" above by the controller's P16 (plan 1f.4, Decisions, Task 11): its view caps it at the default
(`maximumContentSizeCategory`), since the system's toolbar lays its capsules at their natural width and never shrinks
them, and at XL and above they grew past a phone's width (400.67 points at XL, 414.67 from XXL); the system's viewer
still shows with the cap (seen on the screen at XXXL). Its capsules are chosen from the width it is laid out at in its
window, when that width changes and never at a keystroke: four on a 402-point phone, three at 393 (Aa, `+`, outdent
and indent in one), two at 390 (undo and redo join them), and one with the small symbol scale at 375, every capsule at
least 4 points from the window's sides; the same seven items, labels, symbols and order in each. Below 368 points (a
phone with Display Zoom, 320 and 347) the seven cannot be drawn whole by the toolbar's own means, so the bar shows
five, Undo and Redo left out, by the controller's P28; the system's undo gestures and the hardware keys remain (plan
1f.4, Decisions, Task 11, the measured tables). Aa's menu is the system's and follows the text size, by the
controller's P27: at the largest size its items are 126 points tall and it opens scrolled to `Body`, nearest the bar,
so the checked style is seen only after a scroll (`tests/evidence/native-phase-1f4/`).*

### 19.8 Decisions

**D67. The split: a spike, then moving lines, the list and `/`, `@` and chips, the bar and styles.** Risk first: the
drag has no precedent in the app, and the list host is reused by `@`. *The alternative*: the overview's order, chips
first, the most visible gap. *Cost if wrong*: none in code; chips a few weeks later.

**D68. `[[`, `【【` and page links stay in phase 2.** `native-app.md:316-317` puts Pages in phase 2, and a link needs a
page to land on. *Cost if wrong*: §10's and the parity table's 1f rows name them (Correction 1).

**D69. Lines move by the collection view's own drag and drop.** The intent (`native-app.md:216`) and the anti-goal: the
system's lift, preview, autoscroll, cancel and VoiceOver come with it. *The alternative*: a long press and pan of the
app's own, as the web. *Cost if wrong*: the spike says so before 1f.1 begins.

**D70. A drag starts by a long press on a line without the caret, and from the grip on the caret's line; a to-do's
circle keeps its menu.** The web's rule (`page-editor.tsx:2100`), and 1e's circle (`TodoBlockCell.swift:41-42`) is a
built, tested way to the row's actions. *Cost if wrong*: on a to-do row the press is on the words, not the circle
(Correction 7).

**D71. The landing is the web's rule, computed from the rows' frames, shown as a 2-pt line at its depth; not the
system's gap.** The system's insertion index cannot say depth or "before the first child", and one index is two
places in the tree. *The alternative*: `.insertAtDestinationIndexPath`, rows sliding apart. *Cost if wrong*: no rows
sliding apart (F4 asks for 150 ms); a change of intent and a mapping from index to landing.

**D72. A heading holds its section; any other line itself and what is nested under it; one drag holds one such
thing.** The web's `holdOf`; `DraftPlanning.section` ports `sectionRange` already. *Cost if wrong*: none known.

**D73. After a drop the keyboard stays down and no caret is placed; the host shows `Moved '<words>'` with Undo for
8 s, honoured while the document is still the one the move made.** The web's code (`:2126-2133`). The route: the
document view controller's new `onMoved: ((_ label: String, _ before: String, _ after: String) -> Void)?`, called by
`moveHeld` after its `report()`; the day screen shows the notice through its `ScreenNotice` with an `Undo` that is not
the server's slot (NoticeView's `onUndo` hands back an operation id, `NoticeView.swift:11`, `:59`, `:389`: the screen
mints a local id, `move-<uuid>`, and keeps `before` and `after` under it). On `Undo` the screen calls the editor's new
`restoreMove(to before: String, ifStill after: String) -> Bool`, which compares `editedPage.document` with `after` as
strings (the page's stored form, `EditablePage.swift:44`; the web compares `JSON.stringify(editor.document)`), and
when equal sets `editedPage` from `before`, redraws, reports (a `save-editor`), places no caret and answers true; when
not, answers false and the screen shows the web's "Can't undo" words. `replace(document:)` (`:672`) is not used: it is
for a change from outside and reports nothing. Any later report from the editor (`onChange`) withdraws the `Undo`, as the
web's fingerprint retires its notice (`:848-849`). *Cost if wrong*: F5's caret at the end of the moved block
(Correction 4) is one first-responder call.

**D74. No depth or heading rule beyond `moveInTree`.** The web lands a heading nested; the shared cases are the web's.
*Cost if wrong*: F5a, a hint the web has not built either.

**D75. Autoscroll and the lift's haptic are the system's; a light impact at the lift only if the iPhone gives none.**
The anti-goal. *Cost if wrong*: an edge faster or slower than the web's 8 px a frame.

**D76. No line drag on the Mac.** The web's mouse has none (`line-drag.ts:77`). *Cost if wrong*: one flag and a pointer
path to test.

**D77. The list is a view the document owns, never first responder: a strip on the keyboard on the phone, a panel at
the caret on iPad and the Mac.** The line keeps the keyboard and its marked text. *The alternative*: a presented
popover. *Cost if wrong*: the panel's look is the app's, close to the system's popover but not it.

**D78. With the list open, ↑ and ↓ move, Return picks (not while composing), Escape closes and keeps the text, a tap
picks; it closes by BlockNote's rules.** The web's keys. *Cost if wrong*: none.

**D79. `/` offers only the kinds the app makes, in the web's order with its aliases.** An item that cannot be made would
be a dead row. *Cost if wrong*: Brian looks for Page there; it comes with phase 2.

**D80. A chip is one attachment character with a pill image, not a styled run of words.** Core's token is one unit
(`InlineContent.swift:14`); a run of words would let the caret in and break every offset Core and the text view agree
on. *Cost if wrong*: none the web shows; its chip is an atom too.

**D81. A chip reads as `chipLabel` (relative to today, the year off the page's or today's), redrawn when the day
turns.** The web's words. *Cost if wrong*: none.

**D82. A tap on a chip opens its day; a chip's date is not edited.** The web's (b27 §2, §5). *Cost if wrong*: a later
cut.

**D83. The `@` list opens, fills and closes by `maybeOpenLinkList` and `dateItems`; the phone's rows carry no right
label.** The web's code over b27 §1 (Correction 3). *Cost if wrong*: one secondary text.
*As built (1f.3b): "the phone's rows carry no right label" is the web's width rule (plan 1f.3b, Correction 10): no badge
under 900 points of visible width, an iPad in portrait included; from 900 points it shows.*

**D84. A chip is made as `chooseDate` makes it**: a fresh lowercase UUID, `time` `""` for none, the unread rest as text
after it, a space unless whitespace follows. *Cost if wrong*: none.

**D85. VoiceOver reads a chip within the line's value, as its stored words (`@Nov 20 3pm`, D96); the list's count is
announced on open.** *Cost if wrong*: VoiceOver hears "Nov 20 3pm" where the eye sees "Thu, Nov 20 · 3 PM"; a spoken
form per chip is one function.
*As built (1f.3a): overruled by plan 1f.3a's Correction 5: the line's value reads each chip as its pill's words
(`Tomorrow · 3 PM`), as the web's chip is a link whose text is its label; copy and cut keep the stored words.*

**D86. The phone's bar is a `UIToolbar` input accessory in the web's F16 order, less Comment and the dot.** A system
control; Comment has nothing to open in phase 1. *Cost if wrong*: one item.

**D87. iPad puts the items in the shortcuts bar; the Mac has a Format menu; neither has an accessory bar.** The
system's place on each; the web's wide layout has no bar either. *Cost if wrong*: the phone's accessory on iPad, one
branch.

**D88. Undo and redo are the line's, and reach back only to the page's last own change in that line.** The app has no
document history (§10.8); a split, a join, a move, a change of kind, a chip made and a style toggled each clear the
line's stack (D97), so none of them is undone by the bar (a move has its notice). *Cost if wrong*: Undo after a Return
or a chip does nothing; the buttons are disabled when the line's manager cannot undo, so it shows.

**D89. Styles toggle on a selection, from keys, the edit menu's Format and the Mac's menu, through a Core API; nothing
pending at an empty caret.** The system's B/I/U would set attributes Core never sees. *Cost if wrong*: ⌘B then typing
gives plain words; a typing-style state per line.

**D90. Aa on a to-do row shows To-do checked and the rest disabled; `setKind` refuses to turn a to-do into anything.**
B42 (a to-do turned away, with Undo) is not built natively. *Cost if wrong*: a to-do cannot become a bullet in the app
until B42 is.

**D91. The web lifts three things into `src/domain` for their cases, its behaviour unchanged**: the `/` items
(`slashItems`), `dateItems`, and `chooseDate`'s content change (`withDateChip`). `dropAt` stays as it is (DOM
geometry); the app's landing is tested by its own cases. *Cost if wrong*: one web pull request.
*As built (1f.3b): `dateItems` went to `src/components/date-items.ts`, because its words come from
`src/components`, and `src/domain` imports nothing from there. `withDateChip` and `chipTail` went to
`src/domain/date-chip.ts` (plan 1f.3b, Correction 3). The web makes a chip in ProseMirror, so no web function wrote a
chip into stored words. `chipTail` is the web's own decision, and its `chooseDate` calls it. `withDateChip` applies that
decision to the stored words, and its cases were measured from the web editor first (Correction 4).*

Added after the builder check (§19.16):

**D92. Guest rows neither start a drag nor count as a landing; a guest moves with its line only by its `Place`.** The
host draws them and hands them again after each change (`GuestRow.swift:42`, `:53`). *Cost if wrong*: a drop between a
line and its guests lands after the line, and the guests are drawn after the moved line's new place at the next
hand-over, not where the finger was.

**D93. A drop whose held rows are gone is refused in silence: the system's cancel, nothing saved, no notice.** `move`
answers nil, as the web's `moveInTree` does. *Cost if wrong*: he sees the lifted line fly home with no word why; a
notice is one string.
*As measured (Task 12, slice 1f.1, iPhone 17 simulator, iOS 26.5):* the lifted line does not fly home in either case.
With the held line taken out of the page at the drop, its row is gone at once and the preview shrinks and fades where
the finger let go (about 0.4 s). With the drop refused over an unchanged page, the row is back at full strength at once
and the preview again shrinks and fades at the finger (about 0.4 s). In both, nothing is saved and no notice is shown;
the controller ruled this fade to be D93's silent refusal (`tests/evidence/native-phase-1f1/d93-*-frames.png`).

**D94. `/` and Aa both refuse a heading where `canHoldHeading` fails** (a line with a parent or children), although the
web's `/` does not check (`getDefaultSlashMenuItems.ts:68-90` updates or inserts whatever the line is). One rule for
both ways in. *Cost if wrong*: `/` Heading 2 on a nested bullet does nothing in the app where the web makes a nested
heading; the item is drawn disabled so it shows.

**D95. Pills are drawn on day and document pages, edited or not, and a tap opens the day on both; Tasks and Calendar
rows keep plain words in 1f.** The page is where chips are written. *Cost if wrong*: a Tasks row shows `@Nov 20 3pm`
where the page shows a pill, until those rows take the same drawing.
*As built (1f.3a): overruled by plan 1f.3a's Correction 2: pills are drawn on day pages only, as the app draws no
document page in phase 1 (and the tap on a row only shown is not built, Correction 1).*

**D96. The pill draws `chipLabel`; copy, cut and VoiceOver keep the stored words, `mentionText`.** The web copies the
stored form (`page-editor.tsx:178`). *Cost if wrong*: see D85.
*As built (1f.3a): plan 1f.3a's Correction 6: the web's copy passes no page date, so it always carries the year; the
app's copy reads the line's page date, as before. VoiceOver reads the label, not the stored words (Correction 5).*

**D97. The line's undo stack is cleared after a chip is made, a style toggled or a kind changed.** The code already
clears it after every change the page makes (`DocumentViewController.swift:1415-1416`, `:1680`). *Cost if wrong*: no
one-step undo of a chip back to `@query` (the web has one, `:1810-1812`); a registered undo through the page.

**D98. `+` is disabled in a to-do row.** The web's `+` skips `shouldOpen` and would turn a to-do (B42, not built). *Cost
if wrong*: Brian cannot insert a block after a to-do from `+`; Return then `/` does it.

**D99. On the Mac, code has no key and strike's ⇧⌘S is kept only if the build finds it free; B/I/U use the system's
actions.** The system's bindings win on the Mac. *Cost if wrong*: ⌘E on the Mac does not set code, as on the web's
desktop.

### 19.9 Cost, measured

What runs per keystroke with no list open: the trigger check (the two characters before the caret, the line's kind,
the paste flag), the key routing's one optional, and with 1f.4 the bar's state (the line's `canUndo` and `canRedo`, and
at a caret move the copy of the page asked by `press` for indent and outdent). All of it is measured inside M1 and
apart as M10. With a list open each keystroke also runs the filter and one diffable apply of at most 13 rows.

*As built (1f.4): a keystroke refreshes the bar once (its line's `canUndo` and `canRedo`, whether words are selected,
each item set only when it changes); the row facts are read at another row and after a redraw (Correction 3), and the
bar's layout only when its width changes (`FormattingBar.layoutChoices`, counted). The figures are the plan's (plan
1f.4, "Cost, measured" and "Decisions made while building", Task 10).*

*As built (1f.2): the trigger check reads the change the line just took (the words inserted compared with `/`, then
flags, then one dictionary read), never the two characters before the caret (plan 1f.2, Correction 4); with the list
closed a keystroke builds, lays out and filters nothing (counted, plan 1f.2, "Cost, measured", Task 5).*

| | Measured | Bar | Missed |
|---|---|---|---|
| **M1** Typing, 10 and 300 lines, the `linked` workspace, a chip in the typed line and one in every tenth row (`measureTyping`, `native/Tests/TypingFeelTests.swift`) | median per keystroke to the list laid out, Debug, simulator, main and the head turn about, three pairs, one session (§18.9's procedure; main gets the fixture as a test-only patch in a detached worktree) | The head's median within main's on the same run plus the spread (the largest difference between main's pair medians); section 18's 4.0065 ms and 10.56 ms are printed beside it, not judged | The sub-slice stops; the trigger check and the chip's image are the first suspects |
| **M10** The per-keystroke additions alone: the trigger check, and the bar's state at a caret move (the page copied and `press` asked twice) on the 300-line page | median of 100 each | 0.1 ms for the trigger check; 1 ms for the bar's state | The bar's state computed on the next run loop turn and only at a caret move to another line |
| **M2** A list's first show: `/` typed to the list's first layout | median of 20, warm | 16 ms | The list built hidden at the page's first draw |
| **M3** A keystroke with the `/` list open (filter, apply, layout) | median of 50, turn about as M1 | the head's M1 median plus 2 ms | The apply skipped when the items did not change |
| **M4** A keystroke with the `@` list open (`readDate`, `mayRead`, apply) | median of 50, queries from `dates/reading.json` | the head's M1 median plus 2 ms | As M3 |
| **M5** A chip's draw: one pill image, cold, at the default size and at AX5 | median of 100 | 1 ms at AX5 | The symbol's image drawn once per size |
| **M6** Pill images drawn after a word is typed in a row holding ten chips (`applyWords` runs because `Shown.words` changed; `BlockCell.swift:191` skips only when `Shown` is unchanged, so an unchanged configure passes today with no cache) | images drawn, counted | 0 | The cache key fixed before moving on |
| **M7** The landing alone: the pure function over 300 rows' frames and depths, for 100 finger heights (hosted tests have no drop session, so `dropSessionDidUpdate` is not timed; the spike's item 6 times it once by hand) | median per call | 1 ms | The frames cached as a sorted array, searched by halves |
| **M8** A drop: `move` and `moveHeld`'s redraw on 300 lines | median of 10 | 50 ms | Only the moved rows reconfigured |
| **M9** The spike | §19.3 | §19.3 | §19.3 |

The frame time while autoscrolling is not measured hosted: Debug frame times on the simulator do not predict a device.
Brian's hand check judges it (§19.12).

*As built (1f.3a), beside M1 and M6:* M1 is judged on the three existing tests, the chip line's among them, with no chip
in every tenth row: rows not typed into are not on the keystroke path (plan 1f.3a, Correction 9). M6's premise does not
hold: a keystroke does not run `applyWords` for changed words (`wordsWereTyped` sets `Shown.words` first); what a
keystroke drew on main was one token image per chip in `setTypingAttributes`' probe and one blank per chip in
`InlineTextStorage.measure`. M6 counts every image a keystroke draws, of every kind, against a bar of 0
(Correction 4). As measured: M5 at AX5 0.72 to 0.75 ms (bar 1 ms); M6 0 images for three keystrokes in a row of ten
chips, where main drew 60; M1 turn about over twelve pairs in four sittings, no mean increase over 0.1 ms (the head
slower); the chip line's mean is -0.135 ms, the head faster (plan 1f.3a, "Cost, measured", Tasks 5 and 8).

*As measured (1f.1), and how M1's turn about is judged from now on:* one sitting's spread of three medians understates
this machine's noise (main's own runs inside one test vary by up to 1.2 ms while its spread in a sitting was 0.011 to
0.292 ms). The turn about is judged by the paired differences, head minus main, each pair run back to back, over at
least nine pairs across at least three sittings, reported as the mean difference and its standard error with the count
of signs; every median is still printed beside section 18's bars. Under that rule 1f.1 measured, on 300 lines, a mean
of +0.051 ms (standard error 0.095; 4 up, 5 down) and on 10 lines -0.012 ms (5 up, 4 down); every median under its bar
(the highest 8.774 of 10.56 and 3.711 of 4.0065); the to-do row 8.634 against main's 8.759, the line holding a chip
8.694 against 9.010. The controller ruled it no miss of the slice; cost if wrong: at most about 0.3 ms a keystroke on
a 300-line page, still 1.8 ms under the bar (plan 1f.1, "Cost, measured", Task 11).

*As built (1f.2), beside M2, M3, M10 and M1 (plan 1f.2, "Cost, measured", Task 9):* **M2 was missed**: the median of 20
fresh screens read 19.22, 18.78 and 18.82 ms in three runs against 16 (18.47 with the host built hidden at the page's
first draw, measured and reverted). It now passes, at 10.06, 14.24 and 11.05 (and 10.85 and 11.25 in two later runs),
with the measured heights kept in one store for the process, keyed by the size category, the legibility weight, the
horizontal size class, the width and the row's words (ruled R19). The host is NOT built before the first `/`: the
"Missed" column's fallback was not taken (Ruling 14). **M3 is measured in the editor** (`SlashCostTests`: the median
of 50 keystrokes with the list open against the same keystrokes with it closed; Correction 6), **and its bar of 2 ms
between them was missed**: 3.57 to 4.26 ms over eight runs (4.11, 3.60, 3.57 at `9bae7a17`; 3.66, 3.83, 3.93 at
`c24b64c6`; 4.22 at `fa237b13`; 4.26 at `9f7cfa6b`), ruled accepted (R20): the cost is the system list applying a
changed set of rows and configuring their cells, and a bounded look moved nothing. The test now holds the list-open
keystroke to 8.33 ms absolute (one frame at 120 Hz; measured 7.00 to 7.58) and prints the difference every run.
**M10 passes**: the trigger check's medians 0.0000 to 0.0001 ms for `x` and 0.0007 to 0.0017 for `/`, against 0.1.
**A scroll with the list open passes**: one placement a step (60 of 60, none closed), the difference 0.11 to 0.69 ms
against 1. **M1 turn about passes** (the list closed; nine pairs over three sittings): the mean of head minus main
+0.0292 ms (standard error 0.0221) on 300 lines, +0.0058 (0.0149) on 10 lines and +0.0197 (0.0199) on the chip line, no
mean above 0.1; every run of both sides missed the 10-line test's own bar (4.06 to 4.21 against 4.0065, main as often
as the head) on a machine loaded by others.

*As built (1f.3b), beside M4, M10 and M1 (plan 1f.3b, "Cost, measured", Tasks 4 and 8):* **M4's bar is one 120 Hz frame,
8.33 ms absolute** (Debug, simulator), not "the head's M1 median plus 2 ms" (Correction 8, as 1f.2's R20 held M3). It is
measured over the first 50 queries of `dates/reading.json`, each put in place of the last with the list open. **M4 is
undetermined on this machine** (the controller's ruling P29). It was missed in most runs (6 of 10 in Task 8's record
with the bar at 8.33 ms), and its first pass swung by about twice between runs at like loads (6.46 and 13.22 ms at load
averages of 26 and 30), a swing larger than the bar. Nothing in the date list's path was shown to grow with keystrokes.
Its own stages (`DateList.items`, the rows' apply, `rowsHeight`, the placement) cost 0.8 to 2.9 ms a keystroke, and the
rows' apply, 0.6 to 2.3 ms, is the largest of them. A cost that grows with a line's length is not ruled out: a probe's
line of 214 characters rose in both of its runs, by 2.5 ms in one under a climbing load and by 0.1 ms in the other.
After Task 8's fix round one gated run passed, with M4's first pass at 5.4452 ms. The bar stays committed, not loosened,
and "type a date after `@` on a device and watch for a dropped frame" is on the hand-check list. **With the lists
closed** a keystroke reads no date, builds no list and lays out nothing (counted). M10 is met: the `@` check's medians
are 0.0001 to 0.0002 ms for `x`, 0.0008 to 0.0020 for `@` and 0.0010 to 0.0026 for `明天` ending a composition, against a
bar of 0.1. **M1 turn about passes** (nine pairs over three sittings): the mean of head minus main is +0.042 ms (SE
0.014) on 300 lines, +0.020 (0.010) on 10 lines and +0.069 (0.038) on the chip line, none above 0.1. Every M10 and
M1 median is under its bar. A keystroke with the `@` list open measures only a row not yet shown (Ruling 7 fell, P18). The first `@`
of a page costs 2.7 to 4.3 ms more than a measured one, because it builds a measuring list for the four days (P20).*

### 19.10 Shared cases

Under `fixtures/core/`, exported by `scripts/export-core-fixtures.ts` from the web's own functions, each with its
README entry and checked in CI by `--check`:

- `dates/reading.json`: `{ anchor, query, reading: { date, time, used } | null, mayRead }`, `readDate` and `mayRead`
  over every form, Chinese and English, leading spaces, a time alone, years ahead, nonsense.
- `dates/chip-labels.json`: `{ date, time, today, pageDate, chipLabel, pickerLabel, relativeDay, mentionText }`.
- `lists/slash.json`: `{ query, onTemplate, items: [{ title, aliases }] }`, `slashItems` filtered by BlockNote's
  `filterSuggestionItems`; the app asserts its subset in the same order.
- `lists/at.json`: `{ query, anchor, composing, items: [{ title, badge, date, time, pickable }] | null }`, `dateItems`.
- `chips/made.json`: `{ content, range, reading, eventId, after }`, `withDateChip` (the event id given, so the cases are
  stable), the rest after the chip and the space rule included.

  *As built (1f.3b): `lists/at.json` is `{ name, query, today, pageDate, composing, items: [DateItem] | null }`, a
  `DateItem` being `{ kind: 'date', title, badge, reading: { date, time, used } }` or `{ kind: 'hint', title, subtext }`.
  The web's `dateItems` reads both days, the anchor is `pageDate ?? today`, and `pickable` is the item's kind (plan
  1f.3b, Correction 1). `chips/made.json` gains `name` and `caret` (the line offset after the chip and what follows it),
  and its `range` is `[start, end]` in UTF-16 units (Correction 2). `dates/reading.json` is as written.*
- `lines/move.json`: `{ document, moving, target: { id, place }, after | null }`, `moveInTree`: a heading landing
  nested, a target inside what is held, a move that changes nothing, a to-do keeping its props.
- `lines/sections.json`: `{ document, id, held }`, `sectionRange`.

  *As built (1f.4): beside these, `styles/toggle.json`, the style toggle's cases made by BlockNote's own `toggleStyles`
  run headless in the export script (plan 1f.4, Correction 5, Task 2).*

### 19.11 How 1f is checked

**Unit (Core).** The seven case files; `InlineContent.insertToken` and the style toggle over runs, links and tokens;
`EditablePage.move` keeping a to-do's `taskId` (F18).

**Editor (hosted).** The landing over laid-out rows (before, after, before the first child, beside a synced block, not
inside what is held); the list's routing of ↑, ↓, Return and Escape with and without marked text; the list's close
rules; the chip image cache (M6); the bar's enabled states per line; Aa's rules.

**UI tests, real touch, one per new control, in the task that builds it** (1e.3c's lesson: a hosted test that sends a
control's event by hand does not prove a touch reaches it):

- 1f.1: `testHoldingALineMovesIt` (`press(forDuration:thenDragTo:)` on a line without the caret),
  `testTheGripMovesTheCaretsLine`, `testHoldingTheCircleStillOpensTheMenu`, `testUndoPutsTheMoveBack`.
- 1f.2: `testSlashListPicksHeadingByTouch`; `testSlashListPicksByReturn` (the simulator's hardware keyboard).
  *As built (1f.2): both run with the simulator's software keyboard up: `typeKey(.downArrow, modifierFlags: [])`
  arrives as a hardware key and reaches the line's key command, and Return is the keyboard's (`typeText("\n")`); Escape
  is not delivered with the software keyboard up, so it is proven hosted and by his hand check (plan 1f.2, Correction
  10, measured in Task 7). `SlashUITests` (server 3750, part `a`) also holds `testTheSlashListLooks`, on request.*
- 1f.3a: `testTappingAChipOpensItsDay` on an edited row and `testTappingAChipOnAShownPageOpensItsDay` on a row only
  shown. *As built (1f.3a): the second is not built, as no live page shows such a row (plan 1f.3a, Correction 1);
  `ChipsUITests` (server 3751) also holds `testPressingAPillMovesItsLine` and `testTheChipsReadAsTheirLabels`.*
- 1f.3b: `testAtTomorrowMakesAChip` (typed on the simulator's keyboard).
  *As built (1f.3b): typed in English after `useKeyboard(.english)`, in `ChipsUITests` against the chips seed (server
  3751, part `b`). The chip's day is checked against the seed's `DAYTHREAD_TODAY` plus one, never the device's clock
  (plan 1f.3b, Correction 9). Chinese is not typed by XCUITest: it is proven by the shared cases, by hosted tests driving
  `setMarkedText` and `unmarkText`, and by his hand check. Beside it, `testReturnAtTheDateListMakesAChip` (Return at
  `@tomorrow 3pm`) and, on request, `testTheDateListLooks` (`TEST_RUNNER_DAYTHREAD_DATE_LIST_LOOKS=1`): the four days,
  one row, the hint, the panel above a line just over the keyboard and the chip just made, at the default and the
  largest size, light and dark (screenshots in `tests/evidence/native-phase-1f3b/`).*
- 1f.4: one per bar item: `testAaTurnsALineIntoAHeading`, `testPlusOpensTheSlashList`, `testIndentAndOutdent`,
  `testUndoAndRedo`, `testHideKeyboard`.

  *As built (1f.4): in `BarUITests` (server 3750, part `a`), beside `testCommandBMakesTheSelectionBold` (a real ⌘B),
  `testTheSlashListStandsAboveTheBar`, and `testTheBarFitsTheScreen` at the default and the largest size; on request
  `testTheBarLooks` (`TEST_RUNNER_DAYTHREAD_BAR_LOOKS=1`): the bar, Aa's menu open and the `/` list from `+`, at the
  default and the largest size, light and dark (screenshots in `tests/evidence/native-phase-1f4/`). The phones this
  simulator is not (375, 390 and 393 points wide) are checked hosted, the bar laid out in a window of that width
  (`BarFitTests`).*

They do not run in CI (the controller's M10 ruling, `native-phase-1e3c.md:1825-1834`); the builder runs them on the
shared simulator and records the run in the task's evidence.

**Looked at on the real screen at the largest text size (AX5), light and dark**: a chip in a heading, a body line and
a to-do row; a chip wider than the line; the phone's list with 2.5 rows and the caret's line above it; the bar with
items enabled and disabled; a section lifted, and the drop line at depth 0 and 2.

*As built (1f.2): the phone's list is the panel at the `/` (plan 1f.2, Correction 13), below or above its line as the
placement gives, not a strip under the caret's line; looked at by `testTheSlashListLooks`
(`TEST_RUNNER_DAYTHREAD_SLASH_LOOKS=1`) at the default and the largest size, light and dark, with at least 2.5 rows
asserted at the largest (screenshots in `tests/evidence/native-phase-1f2/`).*

**What the simulator cannot show.** Haptics; the lift's feel at 120 Hz; Brian's own pinyin habits (the simulator's
Chinese keyboard is checked, not his); iPad's floating shortcuts bar with a Magic Keyboard; the Mac's click on a chip
(hosted tests do not run on Mac Catalyst, `native-phase-1e3c.md:1825-1834`).

### 19.12 What 1f does not do, and the hand checks

**Left out, recorded.** §19.1's non-goals; F5's caret after a drop (D73); F5a's hint (D74); the web's grip moving
after 6 px with no hold (§19.4); the 4-by-2 style panel (§19.7); the `@` list's right label on the phone (D83); a
pending style at an empty caret (D89); dragging lines on the Mac (D76); F13a's `、` (not built on the web either,
Correction 6); pills on Tasks and Calendar rows (D95); one undo step from a chip back to `@query` (D97); `+` in a to-do
row (D98); code's key on the Mac (D99).

VoiceOver and Switch Control have no way to move a line; a follow-up is the custom actions `Move up` / `Move down`
among a line's siblings, over the same move (`moveHeld` and `onMoved`). Not built in 1f.1.

**Hand checks for Brian, on his data.** On his iPhone: drag `Notes` with its lines to the top of a long day page without
letting go, and back with Undo; drag a to-do between sections and see it stay the same to-do on Tasks; type `@明天 3pm`
with pinyin and `@fri` in English; tap a chip on yesterday's page; turn a line into Heading 2 from Aa and indent a
bullet from the bar; ⌘B with a keyboard if he has one. On the Mac: the Format menu on a selection, and a click on a
chip.

### 19.13 What is built, in order

An estimate for the planner, who decides.

- **Spike** (thrown away): §19.3, eleven items, the chip's tap among them.
- **1f.1** (10): the web's pull request for `lines/move.json` and `lines/sections.json`; `EditablePage.move` and
  `held(by:)` with their cases; the landing (pure, over frames) and its tests (M7); the drag delegate and the lift
  (editing ended, rows dimmed, guests and placeholders refused); the drop line (right to left included); `moveHeld`
  (no caret) and the refused drop (D93); the frames' cache and its redraw rules; the grip, the words' room and its
  real-touch test; `onMoved`, `restoreMove` and the day screen's notice and Undo; M8 and M1 turn about.
- **1f.3a** (7): the web's pull request for `dates/chip-labels.json`; `DateLabels`; the JSON path marking tokens; the
  pill and its image cache (M5, M6), drawn and stored words parted; the day in `Shown`; the tap on an edited row (the
  spike's path) and on a row only shown, with `onDateTapped` and its two real-touch tests; M1. *As built (1f.3a): ten
  tasks, the run split in two parts and a seeded world of chips (3751) among them (plan 1f.3a, Correction 11); no day in
  `Shown` (Correction 3); no tap on a row only shown, and so one real-touch test of the tap (Correction 1).*
- **1f.2** (9): the web's pull request for `slashItems` and `lists/slash.json`; `SlashList`; `EditablePage.setKind`
  lifted out of `applyShortcut`, with `canHoldHeading` ported and its cases; the `CaretList` view in the collection
  view and its compact placement (landscape, the smallest phone); the trigger check and the paste flag; the key routing
  (Return in `line(_:didPress:)`, ↑ ↓ only with nothing marked, Escape); the regular placement and its close on his
  scroll; picking (the query removed, replace or insert, Task, Separator); VoiceOver, sizes, M2, M3, M10, M1.
  *As built (1f.2): eleven tasks (plan 1f.2). One placement at every width, the web's panel at the `/`, so no compact
  strip and no regular placement of its own (Correction 13); no scroll closes it (Correction 14); the pick before the
  key routing (Correction 3); M3 measured in the editor (Correction 6).*
- **1f.3b** (7): the web's pull request for `dateItems`, `withDateChip`, `dates/reading.json`, `lists/at.json` and
  `chips/made.json`; `DateReading`; `insertToken` and `DateChip.make`; the `@` list's opening, the composition's rules
  and reopening; picking, the rest and the space, the stack cleared; its real-touch test; M4, M1.
  *As built (1f.3b): ten tasks (plan 1f.3b): the web's pull request; `DateReading`; `DateList`, `DateChip` and
  `insertToken`; the `@` list on 1f.2's host; the pick and its real-touch test; the keys and theirs; VoiceOver, the
  sizes and the badge by width; the cost; the looks; his checks. Two real-touch tests, the tap and Return (Correction
  9).*
- **1f.4** (9): the style toggle in Core and its cases; the system's B/I/U actions overridden, strike and code keys,
  the Mac's bindings verified (D99); the block keys with ⇧⌘9; the edit menu's items; the Mac's Format menu; the toolbar
  and its items with one real-touch test each; Aa's menu and `+`'s to-do rule; iPad's shortcuts bar; the enabled states
  from a copy of the page (M10); M1.

Side by side: 1f.3a beside 1f.1; 1f.3b's Core work (`DateReading`, its web pull request) beside 1f.2; 1f.4's Core style
toggle beside any of them.

### 19.14 Corrections

1. `native-phase-1.md:363-364` (§10's non-goals) and `native-parity.md:100` put `[[` and page links in 1f;
   `native-app.md:316-317` puts them in phase 2 (D68). The overview (`:29`) already leaves `[[` out. Parity `:68` and
   `:100` to say phase 2.
2. `native-parity.md:67`, `:70`, `:96` to be rewritten as each sub-slice lands: chips drawn and made, styles from the
   keyboard, the phone's nesting buttons.
3. b27 §1 (`docs/design/b27-at-date-states.md`) asks for a quiet right label on the `@` list's rows;
   `styles.css:217-235` hides it on the phone (D83).
4. `editor-interaction.md:25` (F5) puts the caret at the end of the moved block; `page-editor.tsx:2133` keeps the
   keyboard down after a drag (D73).
5. `editor-interaction.md:26` (F5a) refuses a heading where it cannot land; `line-move.ts:10-29` has no such rule
   (D74).
6. `editor-interaction.md` F13a (`、` opening `/`) is not built: `page-editor.tsx` has no `、`.
7. `line-drag.ts:82` lets a to-do's box pick up the line; `TodoBlockCell.swift:41-42` opens the row's actions on a
   long press of the circle (D70).
8. `editor-interaction.md:27` (F6) autoscrolls within 60 px at up to a screen a second; the code uses 48 px and 8 px a
   frame (`page-editor.tsx:2116-2120`); the app takes the system's (D75).
9. `editor-interaction.md:22` (F2) has a six-dot handle on the desktop; the web mounts `sideMenu={false}`
   (`page-editor.tsx:3018`) and its drag is touch only (`line-drag.ts:77`) (D76).
10. `editor-interaction.md:34` (F13) lists Page and Link among v1's `/` items, with heading hints; the web's list has
    no second line (`page-editor.tsx:3022`), and the app leaves Page and Link out (D79).
11. `editor-interaction.md:38` (F16) has Aa open a "style sheet"; the web's is a 4-by-2 panel of line styles, the app's
    a menu (D86).
12. `native-system.md:563` lists how date chips are drawn as not decided; D80 decides it.
13. `DocumentViewController.swift:1507-1526` (`absorb`) speaks of "a chip dragged within the line", the text view's
    own text drag; it stays (nothing here turns it off), and its comment holds.

**Not determined.**

- The system's lift delay on the iPhone and whether it gives a haptic: the spike, on a device.
- Whether `textView(_:primaryActionFor:defaultAction:)` fires for an attachment in an editable text view: the spike's
  item 11.
- Which of ⇧⌘S and the others Catalyst's default menus already bind: 1f.4's first task on the Mac build (D99).
- Whether overriding `toggleBoldface(_:)` and answering `canPerformAction` brings the system's B/I/U into the edit menu
  with `allowsEditingTextAttributes` false: 1f.4's first task.
- Whether a presented popover with `passthroughViews` would keep the line's hardware keys on iPad: one hosted test, if
  D77 is questioned.
- Whether BlockNote's `toggleStyles` runs headless in the export script, for style cases from the web: one attempt in
  1f.4's first task; hand-written cases from the stored form if not.

*As built (1f.4): three of these are answered (plan 1f.4, Decisions, Tasks 2, 5 and 6). Catalyst's default menus bind
⇧⌘S (Duplicate) and ⌘E (Use Selection for Find); ⌘B, ⌘I and ⌘U are the system's `toggleBoldface:` and its kin, and
the eight block keys, ⌥⌘Q included, are free. Overriding `toggleBoldface(_:)` and answering `canPerformAction`
brings the system's Bold, Italic and Underline into the edit menu with `allowsEditingTextAttributes` false.
BlockNote's `toggleStyles` runs headless (Correction 5).*

### 19.15 Decisions the user may want to overrule

Ordered by how much a person would notice.

| | The web | The app | Cost to change later |
|---|---|---|---|
| D70 | A to-do's box picks up the line on a long press | The circle keeps its menu; the words lift the row | One gesture rule |
| D69 | A chip of words 28 px above the finger, a 400 ms hold | The system's lift, preview and timing | A gesture of the app's own (the anti-goal) |
| D73 | The keyboard down after a drop, no caret | The same (F5's caret not taken) | One first-responder call |
| D71 | A drop line at the landing, nothing slides apart | The same; the system's gap not used | A change of intent and an index mapping |
| D77 | The list at the caret everywhere | On the phone a strip on the keyboard; at the caret on iPad and the Mac | One placement |
| D86 | Aa a 4-by-2 panel; Comment; the unsaved dot | Aa a menu; no Comment; no dot | A panel view; one item |
| D90 | Aa turns a to-do into anything, with B42's notice | Aa on a to-do offers only To-do | B42 natively |
| D88 | Undo is the editor's history | Undo is the line's; a Return or a join is not undone | A document history (§10.8) |
| D89 | Styles from the desktop's toolbar and keys; none on the phone | Keys, the edit menu, the Mac's menu; nothing pending at an empty caret | A typing-style state |
| D79 | `/` has Page, Database, Image and the rest | Only the kinds the app makes | Each item with its phase |
| D83 | No right label on the phone's `@` rows | The same | One secondary text |
| D76 | No line drag with a mouse | No line drag on the Mac | One flag |
| D68 | `[[` makes page links | Phase 2 | None now |
| D97 | One ⌘Z turns a chip back into `@query` | The line's undo cleared after a chip; Backspace removes it | A registered undo through the page |
| D94 | `/` makes a nested heading; Aa refuses one | Both refuse one | One rule in `setKind` |
| D98 | `+` opens in a to-do row and a pick turns the to-do | `+` disabled in a to-do row | Enabled once B42 is built |
| D95 | Chips drawn as pills wherever words are drawn | Pills on day and document pages; plain on Tasks and Calendar rows | The same drawing in those rows |
| D99 | ⌘E sets code | ⌘E is the Mac's Use Selection for Find; code from the menu | One key command |

### 19.16 The builder check, and what changed

A builder's check of this section (2026-12-09) named places it could not be built as written. Each was read at the line
it cites before it was taken.

**Blockers.**

1. *A drop through `restructure` brings the keyboard back.* Changed: true (`restructure` takes `from line:` at
   `DocumentViewController.swift:1393` and calls `place(caretIn:)`, whose `becomeFirstResponder` is `:1715`). The drop
   uses a new `moveHeld(_:to:)`: `editedPage` set, `redraw`, `report()`, no caret (§19.4).
2. *Undo of a move has no route.* Changed: true (`NoticeView`'s Undo hands back an operation id, `NoticeView.swift:11`,
   `:59`, `:389`; `replace(document:)`, `:672`, reports nothing). `onMoved(label, before, after)`, a local operation id,
   `restoreMove(to:ifStill:)` comparing the page's stored document strings, and withdrawal on any later report (D73).
3. *No Core call changes a line's kind.* Changed: true (`applyShortcut` is private, `EditablePage+Shortcuts.swift:15-38`).
   `setKind(_:of:)` is lifted in 1f.2 (§19.5). The ruling's "native rule `canHoldHeading`" names a rule Core does not
   have (no match under `native/`); it is ported from the web's Aa into `setKind`, and `/` and Aa both keep it (D94).
4. *`+` contradicts D90.* Changed: true (`page-editor.tsx:3105`, `:3075`). `+` is disabled in a to-do row (D98); it
   types no `/`, as the web's call types none (§19.7).
5. *Pills on every page are not reachable.* Changed: true (`:741`'s JSON `make` marks no token; `BlockCell.swift:76`).
   Pills on day and document pages, edited or not, by the JSON path marking tokens; a tap on a row only shown reaches
   the cell's own recogniser; Tasks and Calendar keep plain words (D95, §19.6).
   *As built (1f.3a): day pages only, and no recogniser for a row only shown (plan 1f.3a, Corrections 2 and 1).*
6. *Drawn and copied words are one string.* Changed: true (`LineTextView.swift:218-229`, `:63-66`). The drawing uses
   `chipLabel`; copy and VoiceOver keep `mentionText`; VoiceOver speaks `@Nov 20 3pm` (D96, D85).
   *As built (1f.3a): VoiceOver speaks the pill's words (plan 1f.3a, Correction 5); the web's copy always carries the
   year, the app's reads the page date (Correction 6).*
7. *The line's undo after a chip or a style.* Changed: true (`redrawLine`, `:1665-1670`). The stack is cleared, as
   `flatten` does at `:1680`; the cost, no one-step undo to `@query`, is stated (D97), and D88 says it.
8. *Return reaches `shouldChangeTextIn` first.* Changed: true (`:1309-1314`). The pick is in `line(_:didPress:)`; ↑ and ↓
   stay with the input method while text is marked (§19.5).
9. *Mac key conflicts.* Changed: B/I/U override the system's `toggleBoldface(_:)`, `toggleItalics(_:)` and
   `toggleUnderline(_:)`; code has no key on the Mac; ⇧⌘S and the rest "to verify on the Mac build" (D99, §19.7).
10. *`CaretList` has no parent.* Changed: true (`loadView`, `:473`). It is a subview of the collection view against its
    frame and keyboard layout guides, as `keyboardEdge` (`:478-487`), laid out by the document view controller (§19.5).

**Wrong facts.** All read true and corrected: `.todo`, not `.task` (`NewBlock.swift:6`); `section(startingAt:in:)` is
internal and gives a sibling index range (`DraftPlanning.swift:24`, `:56`), reached through a public `held(by:)`;
`indent` and `unindent` are internal and change the page, so the bar asks `press` on a copy; what runs per keystroke
with no list open is named and measured (M10); the regular-width list closes on a scroll he makes, not on
`revealCaret`'s (`:1333`, `:1879-1890`); ⇧⌘9 added; the `/` and its query are removed before an item runs
(`SuggestionMenu.ts:129-141`).

**Gaps, each decided.** Guest rows: no drag starts on one, no landing among them, a guest goes with its line only by its
`Place`; kept as the host's to place, because the page does not hold guests (D92). Redraws during a drag: frames cached
after the lift's redraw, dropped on any redraw; a held row gone refuses the drop in silence (D93). The drag item's
provider: empty, local only. The grip: a control the words make room for, leading of the plan button. Separators drag;
placeholders do not. *As built (1f.1): no frames are cached, they are read live (plan 1f.1, Decisions, Task 8); the
grip takes no room (Correction 2); placeholders drag (Correction 1).*
The compact list: at most the room above the keyboard to the caret's line, at least 1.5 rows.
Which layout where: the list by size class, the bar by device; iPad's floating keyboard places the list by the caret
alone. The bar while the holder has the keyboard: acts on no line, and no tap arrives in the hold. Right to left: the
drop line's inset and the pill's symbol on the leading side. Pasted text: a flag set by `replaceSoon` and `flatten`
keeps `/` and `@` shut. Composition: no list opens while text is marked; a trigger committed by pinyin opens it once
committed.

**The split and the spike.** Changed: 1f.3 became 1f.3a (drawn, beside 1f.1) and 1f.3b (made, after 1f.2); the spike
gained items 8 to 11 (the keyboard down, the iPad's text drag, a sync redraw, the chip's tap with both paths), and says
that XCUITest's 20 of 20 shows repeatability, a hand's variation being a hand check.

**Measures.** Changed: M6 counts images drawn after a word changes in the chip's row (the unchanged configure already
draws nothing, `BlockCell.swift:191`); M7 times the pure landing over 300 frames (hosted tests have no drop session);
M1's bar is the turn-about comparison against main, section 18's figures printed beside it; the spike's autoscroll is a
number (200 pt in 1 s held at the edge).
