# Core cases

The cases the native app (`native/`) is held to, made from the TypeScript domain in `src/domain` so the two cannot drift.

- `documents/`: `{ "document": string }`, a page's stored string, one case per file. `day-with-everything.json` is the day page of 2026-10-22.
- `workspaces/`: the workspace around a document, as the app holds it (what the server sends: no receipts, no undo copy, pages without their synced lines).
- `inline-text/cases.json`: `{ content, pageDate, text }`, what `inlineText` reads from inline content.
- `changes/`: `{ before, changes, after }`, a workspace, the changes a command made, and the workspace they give (`null` when `changes.from` is not `before.revision`).
- `commands/`: `{ before, action, rows: { tasks }, after }`, a workspace, a command, the tasks it is predicted to change, and the workspace after it (`after` is `before` when the server refuses it).
- `day-page/cases.json`: `{ name, workspace, date, live, trashed }`, the id of a date's live day page and of its latest page in Trash (`null` for none).
- `day-page/states.json`: `{ name, workspace, date, today, state }`, the day screen's branch (`dayScreenState`): `page` (a live page), `future` (none, a day after today), `trash` (none, a page of the date in Trash), `make` (none). Its today is the area's day, Thu 2026-10-22; no case holds a page whose `trashedAt` is `""`.
- `written-days/cases.json`: `{ name, workspace, days }`, the days `writtenDays` counts, sorted.
- `labels/cases.json`: `{ name, workspace, action, label }`, what the outbox's `labelFor` says of a change.
- `content-key/cases.json`: `{ name, document, key }`, a page's stored string and its `pageContentKey` (a synced block is stored without its lines, and the key is of that form).
- `saves/`: one file per save. `{ before, operationId, expectedRevision, action, after, message }` for a `save-editor` the server takes, `{ before, operationId, expectedRevision, action, refused }` for one it refuses (the domain's message). `same-operation-twice.json` also has `second: { message, after }`, the answer to the same command sent again.
- `today/cases.json`: `{ timezone, at, day }`, the local day of an instant in a time zone.

The to-do row. The script runs in a fixed time zone and never reads the clock; every case states its `today`, which is Thu 2026-11-26 unless it says otherwise.

- `dates/words.json`: `{ date, today, daysBetween, weekday, shortLabel, longLabel, near, sinceLabel, nextDayLabel }`, a date worded the web's ways.
- `dates/tags.json`: `{ name, deadlineOn, attentionOn, today, pageDate, planned, text, passed }`, `taskDateTag` and `deadlinePassed` for each shape of a to-do's dates on today's page, a past page and a future page, planned and not.
- `rows/menus.json`: `{ name, status, role, planned, pageDate, today, menu }`, what `rowMenu` offers (`null` for nothing).
- `rows/another-day.json`: `{ today, options }`, `anotherDayOptions` for a week of days.
- `rows/marks.json`: `{ name, workspace, pageId, blockId, today, planned, marks }`, what `rowMarks` says of one row (its role and plan day are the block's props); `planned` is the `plannedOn` of every to-do of the workspace.
- `carried/cases.json`: `{ name, workspace, taskId, today, since, label }`, `carriedSince` and its `Since` words (`null` for none).
- `repeats/words.json`: `{ rule, words, markName }`, a repeat rule in words and as the mark's name.
- `blockers/cases.json`: `{ name, workspace, blocked, words }`, each blocked to-do's blockers in link order and the words drawn.
- `notices/cases.json`: `{ name, intent, task, day, today, receipt, plannedAfter, text }`, the notice `rowNoticeText` gives a row action.
- `notices/fixed.json`: `{ plannedForToday, notDone, undone, cantUndo, couldntUndo }`, the row's five fixed notices (`rowNotices`).
- `actions/`: one file per row command. `{ before, intent, taskId, day, today, action, receipt, after, plannedAfter, notice }` for one the server takes (`action` is the web's `rowAction`, `after` holds the Undo marker `{ operationId: "cmd-<name>", revision }`; `undo` has no intent and `plan-for-today-from-a-reference-row` the button's own notice), `{ before, operationId, today, action, refused, notice }` for one it refuses.

The morning: the strip above a day's page. Today is Thu 2026-11-26 here too.

- `events/cases.json`: `{ name, workspace, day, events, unreadablePageId? }`, the day's events as `dayEvents` reads them from the pages (`[{ id, title, date, time, line: { pageId, lineId } }]`). `unreadablePageId` names a page holding a node whose `props` is not an object: the web reads that page's chips, the app reads nothing of it.
- `events/times.json`: `{ time, text }`, `shortTime`, the strip's time.
- `events/lines.json`: `{ name, events, line }`, the strip's events line (`eventsLine`: `{ text, more }`, `null` for no events).
- `events/headings.json`: `{ name, document, headingId }`, the page's top-level heading titled Events (`eventsHeading`; `null` for none).
- `events/rows.json`: `{ times: [{ time, text }], cases: [{ name, workspace, pageId, day, anchor, rows }] }`. `times` is `rowTime` (`null` for all day). In a case, `rows` is `rowsFor(page, dayEvents(workspace, day))`, each `{ eventId, time, title, here, untitled, place, taskId, tap }` (`title` is `Untitled event` for none, `here` is the chip being on this page, `place` is `backLabel`); `anchor` is `eventsAnchor` when there are rows, else `null`. `tap` is the app's rule over `resolveLine`: `{ pageId, blockId, date }` when the line is now (`live` or `moved`) on a day page not in Trash, else `null`. A case whose `pageId` is `null` (`a-later-day-without-a-page`) is a later day with no page: `rows` is every event of `dayEvents`, none left out, `here` false, `place` `backLabel` with no page, and `anchor` `eventsAnchor` of an empty document.
- `events/targets.json`: `{ name, workspace, target: { pageId, lineId, taskId? }, resolved: { state, pageId, blockId, day } }`, `resolveLine` (`blockId` `null` when absent; `day` the resolved page's date when it is a day page, else `null`).
- `facts/cases.json`: `{ name, workspace, date, today, facts }`, what `dayFacts` says of a day (`null`: no strip): `{ events, dueSoon, notToday }`, each row `{ taskId, words, tag, setAside }` with `tag` `""` for none.
- `notices/strip.json`: `{ date, today, text }`, the notice `planOnNotice` gives Bring back and Another day.
- `facts-actions/`: one file per strip command. `{ before, taskId, date, today, action, receipt, after, notice }`: `action` is the web's `planOnAction`, `after` holds the Undo marker `{ operationId: "cmd-<name>", revision }`, `notice` is `planOnNotice`'s.

The Tasks screen (`task-lists.ts`). Today is Thu 2026-11-26 here too.

- `tasks/lists.json`: `{ name, workspace, today, view, held, sections, empty }`, `taskListSections`: one list as the screen draws it, `held` the to-dos whose tick is held. A section is `{ date, title, rows }` (`date` and `title` `null` for a list that is not Upcoming); a row is `{ taskId, words, depth, parent, tag, passed, setAside, repeat, blockedBy }` (`parent` the title of the parent outside the list, `tag` `null` for none). `empty` is the view's sentence whether or not the list is empty. `taskListSections` composes from the same pieces what the screen composes inline; the one known difference is a tick in its `saving` phase, where the screen already draws the row done and hides its repeat mark, which the composer (reading the workspace) does not. No case touches that phase. In `a-held-done-repeating-to-do-shows-no-mark` the repeat has already moved to its successor to-do, so the mark is absent because the repeat left this to-do, which is what the web shows; the composer's own done branch is not what that case exercises.
- `tasks/tree.json`: `{ name, workspace, ids, rows: [{ id, depth, outsideParent }], chosen? }`, `asTaskTree` over `taskAncestry` for the listed ids; `chosen` (`two-day-pages-of-one-date`) is the id of the page `taskAncestry` read the to-do's place from. That case is a recorded answer, not a rule the web states: the web's comparator for equal dates never answers 0, so the result depends on the engine's sort for pages in this array order (and for three or more such pages it is the last).
- `tasks/menus.json`: `{ paused, plannedToday, today, groups }`, `listRowMenu`'s two groups for each `today` of a week (an item's `intent` is `{ kind: "plan", date }`, `{ kind: "not-today" }` or `{ kind: "pick" }`).
- `tasks/words.json`: `{ views, empty, loading, upcoming, markDone, actions, parentLine }`: `[view, label]`, `[view, sentence]`, the loading words, `[kinds, deadlineOn, today, text]` (`upcomingLabel`), `[title, text]` for `markDoneLabel` and `actionsLabel`, and `[title, text]` for `parentLine` (`null` for a blank title).
- `tasks/collation.json`: `{ order, pairs }`, the 95 printable ASCII characters sorted by `localeCompare(…, 'en-US')`, and `[a, b, sign]` for each ordered pair of some id and date forms, which is how `getUpcomingByDate` orders them.
- `tasks/actions/`: one file per Tasks command. `{ before, taskId, today, action, receipt, after, notice }` as `facts-actions/`'s, `action` the web's `planOnAction` with no `from`: a to-do planned today and moved to another day keeps its row on today's page, so the web's Today still lists it.

The Calendar (`calendar-days.ts`). Today is Thu 2026-11-26 here too.

- `calendar/days.json`: `{ name, workspace, from, today, days }`, `calendarDays`: the ten days from `from` as the screen draws them, each `{ date, monthDay, relative, weekday, unopened, card, history, rows }`. `relative` is `Today`, `Tomorrow`, `Yesterday` or `null`; `unopened` a day after today without a live page (`!trashedAt`, so an empty stamp is live); `card` `{ title, preview }` when the live page's preview is not empty, else `null`; `history` the sentence of a day before today, else `null`; `rows` `getCalendarTasks` for today and later (none before), each `{ taskId, words, tag, passed }` with `tag` `taskDateTag` on today's page with the planned day (`null` for none) and `passed` `deadlinePassed`. Written by hand in its world: yesterday's, Sunday's and both Dec 3 pages' documents, today's document after its saves (and a reference row of Book the flights), the to-dos with no row (due, done, cancelled, set aside) and the three blank to-dos (a save makes none for a blank row), and the page of 2026-12-02 with an empty trash stamp. Pinned there: blank, done and cancelled to-dos are never listed; a set-aside to-do due on a day is; a reference row is not a plan row; a to-do whose plan row stays on today's page after it was planned on a later day is listed on both days; a date with a page in Trash and a newer live one shows the live one's card.
- `calendar/preview.json`: `{ name, page, lines, max, preview, app? }`, `pagePreview(page, lines, max)` (`the-defaults-two-lines-max-120` calls it with its defaults, which `lines` and `max` state). `app`, where present, is what the app gives instead: the web cuts between the halves of a surrogate pair, and the app drops the lone half.
- `calendar/words.json`: `{ daysShown, loading, history: { withPage, withoutPage }, cards, headers }`: the days shown, the loading words, a past day's two sentences, `[date, today, title]` (`cardTitle`) and `[date, monthDay, fullWeekday]`.

The day draft. A case that mirrors a web test names it as `test` and is built on that test's days (its today is Thu 2026-10-22); the others are on Thu 2026-11-26. Every input is made by the server's commands except these, written by hand because no command makes them: in `documents.json`, "an item with no state is not open, so the draft is settled", "ready with no items", "not json" and "the written-days draft: ready, no items, moreOpen empty"; in `views.json`, "a draft whose document does not parse", "rows applied before rows were kept" (its items' `row` removed), "the draft in Trash" and "a carried to-do with no createdOn has no since".

- `draft/recipe.json`: `{ recipe }`, the web's `DRAFT_RECIPE`: how drafts are made now.
- `draft/documents.json`: `{ name, document, draft, settled, stale }`, a draft page's stored string as `draftOf` reads it (`null` when it does not parse, and then no `settled` or `stale`), with `draftSettled` and `draftStale`.
- `draft/planning.json`: `{ name, test?, document, tasks, range: { start, end }, planningEnd, moreOpenAfter }`, `planningRange`, `planningEndIndex` with `tasks` the known task ids, and `moreOpenAfterIndex` (`-1` for none).
- `draft/same-words.json`: `{ text, words }`, `sameWords`, the words two lines are compared by (lowercased as JavaScript does in English).
- `draft/views.json`: `{ name, test?, workspace, pageId, view }`, what `draftView` shows of the page's draft (`null` for none).
- `draft/skipped.json`: `{ name, test, workspace, day, skipped }`, `skippedDays` as `[taskId, [days]]` in its order.
- `draft/skipped-labels.json`: `{ days, on, text, full }`, `skippedLabel`, a band's skipped days in words.
- `draft/line.json`: `{ name, view, ask, offline, held, state, words }`, the line's state (`draftLineState`, `view` as `{ status, items: <count> }` or `null`, `ask` one of `in-flight`, `lost`, `failed`, `done` or `null`) and its words (`draftLineWords`, with the view's count shown).
- `draft/notices.json`: `{ applied, skipped, notApplied, notSkipped, cantUndo }`, the notices' words (`appliedNotice`, `skippedNotice` as `[n, text]`, and `draftWords`).
- `draft/more-open.json`: `{ words, add, added, addToday }`, the fold of the open to-dos below the page (`moreOpenWords` as `[n, text]`), the `+` button's accessible name (`addOpenLabel` as `[title, text]`), and the notice and hover of adding one (`draftWords`).
- `draft/move-days.json`: `{ today, on, days, labels, pickerFirstDay }`, `moveDays` (the days Move to and Another day offer after the draft's day `on`), their `shortLabel`s, and `pickerFirstDay`, for each day of a week with `on` today and the day before.
- `draft/move-words.json`: `{ labels, moved, dayNames, anotherDay, moveTo, anotherDayTitle, notMovedLater, notMovedElsewhere }`, the words of Move to and Another day: `moveLabel` as `[todos, items, text]`, `movedNotice` as `[moved, date, left, text]`, `moveDayLabel` as `[label, date, text]`, `moveAnotherDayLabel` as `[label, text]`, and `draftWords`.
- `draft/actions/`: one file per draft command. `{ before, pageId, itemIds, today, action, receipt, refusal, after, ticket }`: `action` is the web's builder's (`applyDraftAction`, `skipDraftAction`, `reopenDraftAction`, `snoozeDraftAction`, `moveDraftAction`, or an `undo`); `receipt` is `null` and `refusal` the server's message when it is refused, and `after` is then `before`; otherwise `after` holds the Undo marker `{ operationId: "cmd-<name>", revision }`. `ticket` is `draftTicket`'s for a skip, read from `after`, else `null`. The cases of Move to and Another day add `date` (the command's, `null` for an undo), `moved` and `left` (a done Move to: the ticket's items moved to `date` by this command, and the ticket's to-dos less that count; else `null`) and `notice` (what the web says: `movedNotice`, or a refusal's `draftWords`; `null` for an undo); `undo-a-snooze-then-reopen` adds `then: { action, receipt, refusal, after }`, the reopen of the same ticket after the undo.

These files are generated. Never edit them by hand; CI fails when they differ from the domain. To regenerate them:

```sh
npm run fixtures
```
