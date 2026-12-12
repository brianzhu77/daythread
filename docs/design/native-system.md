# The native app's system

- Author: Claude · 2026-11-25 · status: **started in phase 0; the strings of phases 1a to 1d.3a added and seen on the
  simulator** (1c's screenshots in `tests/evidence/native-phase-1c/`, 1d.3a's in `tests/evidence/native-phase-1d3a/`). Brian's rule (2026-11-25): where a system component
  and the web's look conflict, native wins. The rule and its table are in `docs/design/native-app.md` section 9.
  `DESIGN.md` stays the web app's system.

## The rule

1. Use the system component with its default appearance.
2. If it needs to be ours, configure it (the tint, a symbol, a title), never restyle it.
3. Build a view only where the system has none, from system materials, text styles, spacing and colours.

## What is ours

- **The tint:** Thread Blue `#0090ff`, the same in light and dark, as the app's accent colour
  (`native/App/Assets.xcassets/AccentColor.colorset`). The system decides where it shows.
- **The mark:** the app icon (`native/App/Assets.xcassets/AppIcon.appiconset`). Nothing else in the app draws it yet.
- **The voice:** quiet copy. On-screen text states data or state; menus show titles only. The web's terms are kept
  (page, to-do, Today).

## Strings on screen today

| Text | Where |
| --- | --- |
| Offline · showing what was last loaded | The status line, in the day's header under the title (footnote, secondary colour), when the device is offline and a copy is shown |
| Offline · showing what was last loaded · 1 change will be sent (· N changes will be sent) | The same line, with changes waiting to be sent; the web's words |
| Changes aren't kept on this device | The status line when the store on the device could not be opened; it comes before offline and a failed update |
| Couldn't update · showing what was last loaded | The same line, when a pass failed for any other reason |
| Couldn't save · draft kept | The status line while the page's draft is kept and not sent (its page is gone or in Trash, or the server would not take it); the web's words. It comes right after "Changes aren't kept on this device", before every other line |
| Offline · saves when you're back (· 1 change will be sent, · N changes will be sent) | The status line when the device is offline and the page on screen has words not saved; it takes the place of "Offline · showing what was last loaded", with the changes waiting to be sent said after it. The web's words |
| Not saved yet · trying again | The status line when the page's save failed for a reason other than the network and goes again on the schedule; before "Couldn't update · …". The web's words |
| Latest loaded · your changes are below their lines | The status line after the page on screen was merged with the server's and a line both changed went in twice (the server's, then his below it); until he types again. After the lines about his unsaved words, before "Offline · showing what was last loaded". The web's words |
| Couldn't load, Retry | The whole screen, when a pass failed and there is no copy to show |
| Today, Yesterday, Tomorrow | The small word above the day's title when the day is one of these (subheadline, semibold; `Today` in the app's tint, the others in the secondary colour). The day's header is the page's first row and scrolls with it; the navigation bar has no title |
| Tue, Nov 3 | The day's title, the web's `longLabel`: short weekday, month and day in the reader's language, no year (large title, bold; it grows with the text size up to accessibility extra large and no further, as the system caps its own large titles, so every date of a year stays one line on an iPhone 17), with a small `chevron.down` in the secondary colour after it. It is one plain button; it opens the system's calendar, a dot on each day with something written, in a popover anchored to it (a sheet on the phone) |
| Today, Tue, Nov 3. Choose a date | The title button's accessibility label, the web's; the relative word only when there is one |
| Tuesday, Nov 3 | The long form, used only inside sentences; `<day>` below is this text |
| Previous day, Next day | The accessibility labels of the navigation bar's trailing chevrons (`chevron.left`, `chevron.right`, no text): bar buttons with no glass capsule (`hidesSharedBackground`), tinted the secondary label colour. Next is disabled from today on |
| Today | On a regular-width screen only (iPad, Mac): a plain text item before the chevrons, the same quiet look, while another day is open. On the phone the Today tab does it |
| More | The accessibility label of the navigation bar's last item (`ellipsis`, no text, the same quiet look); its menu holds the address and "Sign out". Not shown when its menu would be empty |
| No page for <day>, Add page | A past day with no page, in place of the page |
| <day> hasn't happened yet, Create page | A future day with no live page (its page in Trash too, the web's order), in the day's header under the title and above the strip (the system's content-unavailable view, so the rows under it follow it), not in the list's background |
| Today's page is in Trash. (The page for <day> is in Trash.), Restore, Add a new page | Today or an earlier day whose page is in Trash; "Restore" only when the page names its trash entry |
| Couldn't add a page · try again | The second line of those states when "Add page" or "Add a new page" did not go through |
| Couldn't create a page · try again | The same, when "Create page" did not go through |
| Couldn't restore · try again | The same, when "Restore" did not go through; the web's words |
| Daythread | The sign-in screen's title |
| Email, Password, Sign in | The sign-in form |
| That didn't work · Check the email and password | Under "Sign in", wrong email or password |
| Confirm your email first | Under "Sign in", address not confirmed |
| This address isn't on the invite list yet | Under "Sign in", not invited |
| Too many tries · Try again in 30 s (or in 4 min) | Under "Sign in", when asked to wait |
| Couldn't sign in · Try again | Under "Sign in", offline or any other failure |
| Sign out | The More menu, while a session is stored; the address the server last gave is above it, disabled |
| 1 change not sent (N changes not sent), Sign out and discard, Cancel | The alert after "Sign out" when changes are still not sent after one try |
| Not saved | The held button's accessibility label (`exclamationmark.triangle` in the system's red, no text, no capsule), in the navigation bar between Next day and More, shown while a change is held or a draft is kept and not sent. The app merges a held tick itself (dropped when the server has it, sent again when only something else about the to-do changed) and shows this only when both sides changed the to-do's status differently, or the to-do is gone. A tick the server says may already be in is asked about unless the server already has it |
| Not saved — ticked "…" was changed elsewhere | The held menu's section title, held because the row changed elsewhere; the web's sentence, with the change's label |
| Not saved — "…" was deleted elsewhere | The same, for a to-do that is gone ("it" when the label names nothing) |
| Not saved — ticked "…" · changed since | The same, held because something changed since |
| Not saved? — ticked "…" may already be in | The same, held because it may already be applied |
| Not saved — can't do this now: ticked "…" | The same, refused for any other reason; the web's sentence with a straight apostrophe (the web's source writes a typographic one; the app keeps straight apostrophes, as its other strings do) |
| Keep mine, Discard | Each held change's actions; "Keep mine" only when it was held, not refused; "Discard" destructive |
| `<day> · <reason>`: Tue, Nov 3 · This page is in Trash (· This page is gone, · the server's reason) | The "Not saved" menu's section title for a draft the engine keeps and does not send, before the held changes: the page's day in its short form ("Tue, Nov 3", not the long `<day>` above) and why. The button shows for such a draft as for a held change. The day is left out when the copy no longer has the page. Today or an earlier day whose page is in Trash shows its empty state, not the draft's status line |
| Copy draft, Discard draft | That section's actions: "Copy draft" puts the draft's words on the pasteboard as plain text, one line per row; "Discard draft" (destructive) drops the draft, and the page is drawn as the server has it |
| 1 later change waiting (N later changes waiting) | The held menu's last line, disabled, while changes wait behind a held one; the web's words |
| Round trip · N of M pages fail | The More menu, Debug builds only, when any page's document does not write back |
| Untitled | A page reference whose page has no title |
| Undo | The notice's only button (a plain system button, footnote text), and the notice's accessibility action of the same name. The notice's other words are composed by the app from `native-phase-1.md` §11.5's table and are listed below |
| Moved to Fri, Nov 27 | The notice after a move (`Tomorrow`, an Another day option, a day picked); the day in the long form. 8 seconds, with `Undo` while it is offered |
| On today | The notice after `Bring to today` on a past day, and after `Plan for today` from a reference row's swipe or menu; and after the strip's `Bring back`, or today picked in its calendar. 8 seconds, with `Undo` |
| Moved to Sat 11/28 | The notice after a day of a `Not today` row's `Another day` menu, or a later day picked in its calendar: the day in the short form (a row's move says `Moved to Sat, Nov 28`), as on the web. 8 seconds, with `Undo` while it is offered |
| Planned for today | The notice after the reference row's own `Plan for today` button. 8 seconds, with `Undo` |
| Not today — won’t carry over, Not on Fri 11/27 | The notice after the off item when the to-do was set aside: the first on today's page (an em dash and a typographic apostrophe, as the web writes it), the second on another day's. 8 seconds, with `Undo` |
| · due Fri still tracked | Added to those two when the to-do has a Due date: `Not today — won’t carry over · due Fri still tracked` |
| Removed from Fri · still planned for Mon | The notice after the off item when only a stale row left (the server's message begins `Removed from`): the row's day, then the day the to-do is planned for after the answer. 8 seconds, with `Undo` |
| Cancelled | The notice after `Cancel task`. 8 seconds, with `Undo` |
| · Next Mon, Dec 7 | Added to `Cancelled` when the server's receipt names exactly one next to-do of a repeat (`Cancelled · Next Mon, Dec 7`; the year only when it is not this one's) |
| Restored | The notice after `Restore`. 8 seconds, with `Undo` |
| Undone | The notice after `Undo` went through. 4 seconds, no button |
| Couldn't find that line | The notice when an events row's tap finds no line to go to (`native-phase-1.md` §14.7, the web's `line-ref-chip.tsx`; ASCII apostrophe): the event is read again from the state drawn last, and its line is gone, on no live day page, or not drawn by the list once its day is shown. 4 seconds, no button. A tap that finds its line commits his composition, puts the keyboard away and scrolls the line a third of the way down, tinted for 1.5 seconds; on another day that day is shown first, then the line, after its draw |
| Can't undo · changed since | The notice when the server refused the Undo because something changed since ("Cannot undo after later changes"). 6 seconds, no button; a straight apostrophe, as the web |
| Couldn't undo · your text is kept | The notice when the Undo failed for any other reason (no connection, his words not saved first). 6 seconds, no button |
| Not done · your text is kept | The notice when a row action, a strip action (`Bring back`, a day of `Another day`) or a draft's decision (a suggestion's `checkmark` or `xmark`, `Apply all`, `Dismiss`), or a move from the draft (a day of the `Skipped` notice's `Move to`, of a suggestion's `Another day`, or a day picked in their calendars, also when its menu was made before the account's midnight or the choice cannot go now) was not sent (the page's words could not be saved first, or no connection), failed or was refused for another reason than the two below: nothing changed. 6 seconds, no button. The web's words |
| Applied, Applied 2 (Applied N) | The notice after a suggestion's `checkmark` or the draft's line's `Apply all` (`native-phase-1.md` §13.8): the server's count, which is fewer than asked when some were decided elsewhere meanwhile (what was left stays a suggestion while the page still shows it). 8 seconds, with `Undo` while the server's slot holds it, as a row action's; its Undo is the server's `undo` |
| Skipped, Skipped 3 (Skipped N) | The notice after a suggestion's `xmark` or the line's `Dismiss`: the server's count (the web shows the asked count, as it draws the skip ahead; the app waits for the answer). 10 seconds, the web's time for it, with `Undo` throughout: its Undo is `reopen-draft`, which does not use the server's slot, so it is not withdrawn when he types or the slot moves, and it does not hold back the draft's `set-draft`. When the skip set aside a to-do it also offers `Move to` (below), and comes back after `Moved to …`'s `Undo` |
| Not applied · changed elsewhere | The notice when the server answered an apply `Nothing to apply` or `No draft for this day` (the draft went between the hand-over of his words and the server; every other refusal says `Not done · your text is kept`), or when none of the suggestions he chose is still shown once his words are handed over (nothing is sent then; with some left, only those are sent). 6 seconds, no button; the suggestions stay as the page shows them |
| Not skipped · changed elsewhere | The same for a skip (`Nothing to skip`, or `No draft for this day`) |
| Move to | The `Skipped` notice's second control, when the skip set aside at least one to-do (slice 1d.3b): its menu is titled `Move to` (every skipped item a to-do), `Move the to-do to` (one of several) or `Move 2 to-dos to` (`Move N to-dos to`), and holds the days of `Another day` after tomorrow (`Sat 11/28`, `Mon 11/30`), then `Pick date…`, whose calendar has nothing selected and tomorrow as its first day, anchored on the button. A day chosen dismisses the notice and sends `snooze-draft` with the skip's ticket once his words are handed over; nothing on the page is dimmed meanwhile, and every other action is held. A day picked in the calendar is sent after it closes, even when the notice has gone meanwhile; a calendar cancelled shows the same `Skipped` notice again for 10 seconds, on the day it was made only. A menu or calendar made before the account's midnight sends nothing (`Not done · your text is kept`) |
| Moved to Mon, Nov 30, Moved 2 to Mon, Nov 30 | The notice after `Move to`, worded from the state holding the answer: how many of the skip's items that state shows moved, then ` · 1 changed elsewhere` (` · N changed elsewhere`) for its to-dos that were not. 8 seconds, with `Undo` while the server's slot holds it (so it holds back the draft's `set-draft`); its Undo is the server's `undo`, and once done brings the `Skipped` notice back, with its own `Undo` and `Move to`, for 10 seconds, instead of `Undone`. Refused: `Can't undo · edited since`. Withdrawn when he types: the move stands |
| Not moved · pick a later day | The notice when the server answered `snooze-draft` `Pick a later day`. 6 seconds, no button; the `Skipped` notice does not come back |
| Not moved · changed elsewhere | The same for `Nothing to move`, `Changed elsewhere since; nothing moved`, `No draft for this day` or `Not a day page`; any other refusal, a failure or no connection says `Not done · your text is kept` |
| Added | The notice after a row's `plus` under `N more open` (`native-phase-1.md` §13.8): the to-do planned for today. 8 seconds, as `Applied`, with `Undo` while the server's slot holds it; its Undo is the server's `undo` |
| Moved 'Long walk' (Moved '<words>', Moved 'block') | The notice after a line (or a section) is dropped in a new place on the day page (slice 1f.1, D73): the first held line's words as the web writes them, not trimmed and not cut, in straight apostrophes; `Moved 'block'` when that line has no words. 8 seconds, with `Undo`, which is the screen's own (it takes no server slot and holds nothing back): it puts the page back as it was before the move, saved as any edit is, and the notice goes with no `Undone`. It is withdrawn, the words staying, by anything he changes on the page after it (a key, another drop), by a row's action, and by leaving the day. Tapped while a line composes, the composition is committed first; when the page is then no longer, byte for byte, the one the move made (his committed words, or a change from another device drawn meanwhile), nothing is put back and the notice says `Can't undo · edited since` |
| Can't undo · edited since | The notice when the server refused the Undo of a draft's apply, of an `Added`, of a move from the draft (`Moved to …` after `Move to` or a suggestion's `Another day`), or the reopen of a skip, because something changed since: the web's words for the draft (a straight apostrophe). A row's or the strip's refused Undo keeps `Can't undo · changed since`. 6 seconds, no button |
| (the rest of the row's actions), Cancel | `More` in a row's swipe opens the system's action sheet (`UIAlertController`, `.actionSheet`, default look): the Another day options, `Pick date…` and `Cancel task` (destructive) in the web's order, then the system's `Cancel`. A popover from the row, on a wide screen and, on iOS 26, on the phone too, where the system shows no `Cancel` item: a tap outside the popover puts it away |
| (the system's calendar) | `Pick date…` opens the system's calendar (`UICalendarView`, as the day's title opens it): no day selected, today the first that can be picked, the days before it greyed by the system. A popover from the row on a wide screen, a sheet on the phone; picking a day closes it and moves the to-do there |
| Complete <the to-do's words> | A to-do circle's VoiceOver label, the web's; its value is "done", "cancelled" or "not done" |
| Cancelled | A to-do row's marks line, under its words (footnote, secondary colour), on a cancelled to-do's row; the only mark such a row draws besides `Reference` |
| Due today, Due tomorrow, Due Sun, Due Wed 12/2, Due that day, Start tomorrow, Start Mon · Due Sun 12/6, Unscheduled | The date tag, first on an open to-do's marks line; the web's words (`taskDateTag`), with the day worded against today, or against the row's own plan day for a plan row |
| Was due Mon | The same tag when the Due date has passed (before today and the row's day), in the system's red; the line's only red |
| Since Nov 3 (Since Nov 3, 2025) | The same line, on today's plan row of an open to-do carried for a week or more; the year only when it is not this year's |
| `repeat` symbol | The same line, on an open to-do that repeats: the symbol alone (a text attachment, footnote size, secondary colour); VoiceOver reads the repeat's name, `Repeats every week` (`Repeats every 2 weeks on Mon, Thu`, …) |
| Reference | The same line, on a reference row (any status, as the web), at regular width only (iPad, Mac); a phone does not draw it |
| Moved to Fri 11/27 | The same line, on a plan row whose to-do was planned on a later day since, at regular width only |
| Blocked by Buy paint, Blocked by 2 | A line of its own under the marks (or alone in their place), on an open to-do blocked by open to-dos: the blocker's title for one, the count for more. From slice 1e.3c a control (the marks line, below): one blocker's line on a live day page is a button, several a menu of their titles that opens on touch-down; the line opens on the page shown at once, scrolled without animation so the line's row is a third of the way down where the page allows, and on another day's page in place, at that page's first draw (another day's not while an action is out; neither, on the page shown or another day, while a sheet is coming or up); a blocker whose line is on a document page is words |
| Due tomorrow, Since Nov 3; Repeats every week; Blocked by Buy paint | The marks line's VoiceOver elements, after the words: the marks drawn at that width, in order, comma-joined, without the repeat and `Blocked by` (none when they are all the row has); then the repeat mark, a button named for the repeat (no hint); then the `Blocked by` line, a button (one blocker whose line is on a live day page), a button opening the blockers' menu (several), or words (one whose line is on no live day page, or that has none); each framed on what it draws |
| Tomorrow, Not today, Not on Fri, Remove from Fri, Plan for today, Bring to today, Restore, More | A to-do row's trailing swipe (the system's swipe actions, default look), the web's phone bar's first actions then `More`: today's plan row `Tomorrow` (unless planned tomorrow), the off item, `More`; a later day's plan row the off item (`Not on Fri`, or `Remove from Fri` when the to-do is planned on another day), `More`; a reference row `Plan for today` (unless planned today), `More`; a past day `Bring to today`; a cancelled row `Restore`. `More` is there when the menu holds more and is reported, the host shows what it holds. No action runs on a full swipe. None on a done row, a text row, the row being typed in, or anywhere while words are selected |
| Tomorrow · Fri, Nov 27, Another day, Tomorrow · Fri 11/27, This weekend · Sat 11/28, Next week · Mon 11/30, Pick date…, Cancel task | The row's menu: every action in the web's `⋯` order, as the system menu of the row's circle (a touch and hold, a click and hold or a secondary click; a tap still ticks). `Tomorrow · Fri, Nov 27` and the off item first on a plan row (`Plan for today` first on a reference row, `Restore` alone on a cancelled one, `Bring to today` alone on a past day), then `Another day` as a titled inline group of the web's options (`Tomorrow · Fri 11/27` only where Tomorrow is not already first) and `Pick date…`, then `Cancel task`, the one destructive item. The same menu opens with ⌘/ at the caret of the row being typed in (the system's edit menu), and its items, flattened, are the words' VoiceOver custom actions |
| Plan for today | The reference row's own button, on every open reference row (also one already planned today, as the web): a plain system button, caption text in the secondary colour, at the row's trailing end, level with the words' first line, the words and marks ending before it; from the accessibility text sizes it goes under the words and marks, where they start, and the words keep the row's width (as the web wraps it under a title that would get too narrow, and as the notice puts its button) |
| Preparing… | The draft's line (`native-phase-1.md` §13.4), the strip's first row, directly under the day's title and status line and above the events line, on today only: while the app's ask for today's draft is out and no suggestion is shown, the system's small progress view (`ProgressView`, small control size) then these words (U+2026), secondary colour, subheadline text. Again while a second ask runs after `Retry` |
| 1 suggestion, 3 suggestions (N suggestions) | The draft's line when the page shows suggestions of today's draft: the count of the suggestions the list draws (not the stored items, nor a newer state's while his words are behind the server's page and not yet merged: the rows drawn are counted, and `Apply all` and `Dismiss` name those), secondary colour, then the buttons `Apply all` and `Dismiss`. Also while today's stale draft is asked for again: its suggestions stay, and the line keeps their count rather than `Preparing…` |
| Apply all | A plain system button (borderless) after the count, in the accent colour: the line's one primary action, the only accent in the strip |
| Dismiss | A plain system button (borderless) after `Apply all`, quiet: the secondary colour |
| Couldn’t draft | The draft's line when an ask of this run failed or got no answer in 60 seconds and nothing is stored, or the stored draft is marked failed and none of its items is decided (then after the count and its buttons, on the same line when it fits): a typographic apostrophe, secondary text like the rest. The web colours it as a warning; here nothing in the strip is red (recorded difference). Followed by `Retry` |
| Retry | A plain system button (borderless) after `Couldn’t draft`, quiet (secondary colour): asks for today's draft again, whatever the asks before; the line says `Preparing…` while it runs. Disabled (the system's dimmed look, read so by VoiceOver; the line's words do not change) while the app is offline or signed out, and enabled again when it is back |
| Offline | The draft's line when the app is offline and no draft is stored: the words alone, secondary colour |
| 3 suggestions, Couldn’t draft | The draft's line for VoiceOver: each segment's words are an element of their own (`3 suggestions`; `Couldn’t draft`; `Offline`; or `Preparing…` alone), each followed by that segment's buttons, each its own element with its title, so `Retry` is heard right after `Couldn’t draft`. `Apply all` and `Dismiss` are disabled while any action of the screen is out. Every button of the line is at least 44 by 44 points; the segments sit on one line when they fit, else one under another, and from the accessibility text sizes each segment's buttons go under its words. No line: no draft stored and no ask out, a ready draft with nothing open, another day, or today's page in Trash; the strip is hidden only when it has neither facts nor a line |
| Book the flights, Thu 11/19 | A suggestion of today's draft (`native-phase-1.md` §13.5), a row of the page's list that is not a line of the page, where applying it would put its row: after the last row of its anchor's whole block (a suggestion that fills an empty row is drawn in that row's place, the empty row then not in the list though it stays a line of the page; the row he is in stays, with the suggestion after it, until the caret leaves it, and a row holding words or with rows nested under it is never taken out; one with no anchor (or an anchor gone or outside the planning part) at the planning end, after the planning heading and the to-do rows right under it, an empty row not counted, so on the template's page right after `TODO`; one whose anchor his typing removed is not drawn until the next state). Its words, a carried to-do's current title or the line's own, in the secondary colour; under them, as a row's marks line (footnote, secondary colour), the short date of the day the to-do was made or the line written, or nothing. The mark his row of that kind has, dashed: a dashed circle for a to-do, a dashed dot for a bullet, none for a line. No box, no background. On today only |
| skipped Sat, Sun, skipped 5 times | A carried to-do's small text under its words in place of its age when he skipped it from earlier days' drafts: the web's words, up to three days, then the count |
| Another day | The menu button at the end of a skipped carried suggestion's small text (slice 1d.3b, `native-phase-1.md` §14.6), after ` · ` (`skipped Tue, Wed · Another day`), or under it when both do not fit: footnote, the small text's secondary colour, the pop-up indicator; its label `Another day`. Only on a carried to-do skipped on earlier days, never on a new to-do, a bullet or a line, and none while suggestions are held. Its menu is titled `Move to` and holds the days of `Another day` after tomorrow (`Sat 11/28`, `Mon 11/30`), then `Pick date…`, whose calendar has nothing selected and tomorrow as its first day, anchored on the button; the same choices are the row's VoiceOver custom actions after `Apply` and `Skip` (`Move to Sat, Nov 28`, `Move to another day`). A day chosen sends `move-draft` once his words are handed over, the row dimmed while it is out, and only while the page still shows the suggestion (else `Not moved · changed elsewhere`, nothing sent); a day picked in the calendar is sent after it closes, and a cancelled calendar sends nothing. The suggestion leaves with the state holding the answer, and the notice says `Moved to Sat, Nov 28` for 8 seconds with `Undo` while the server's slot holds it: its Undo is the server's `undo` (`Undone`, the suggestion back, held if he typed in the last 3 seconds; refused, `Can't undo · edited since`). Refused: `Not moved · pick a later day` or `Not moved · changed elsewhere`; a menu made before the account's midnight, a failure, no connection or a choice that cannot go now: `Not done · your text is kept` |
| `checkmark`, `xmark` | A suggestion's two quiet buttons at the row's trailing end, plain system buttons with these symbols in the secondary colour, each 44 by 44 points, always shown, also with a pointer (the web shows them on hover only: recorded); from the accessibility text sizes they go under the words. `checkmark` applies it (`apply-draft`), `xmark` skips it (`skip-draft`). While a suggestion's decision is out its words, small text, mark and buttons are in the tertiary colour; while any action of the screen is out, no suggestion's button does anything. No swipe and no menu on a suggestion, but a skipped carried one's `Another day` (its row above) |
| Apply Book the flights, Skip Book the flights | The buttons' labels (`Apply <words>`, `Skip <words>`), for Voice Control and Full Keyboard Access. The row is one accessibility element: UI automation lists the two buttons under it (it builds a cell's elements from its views), but whether Voice Control offers them by these names, or only the row's custom actions, is to be checked by hand (task 15) |
| Suggestions ready | The draft's line while today's suggestions are held (`native-phase-1.md` §13.6): suggestions became ready, after a draw of today with none on the same visit, less than 3 seconds after he last typed. Secondary colour, then the button `Show`; no `Apply all` or `Dismiss`, and no suggestion (nor `N more open`, unless it was drawn before they came) is drawn, the empty slot a fill would take staying a row. Typing is a text change in a line (a character, a deletion, a paste, a dictation, marked text changing, a composition he commits, an undo or redo of his text) or a key the page takes (Return, Tab, Shift-Tab, a Backspace that joins lines, an arrow that leaves a line); a composition committed from outside is not. The hold is decided when a state is drawn, never on a key. A page he comes to with its draft stored shows its suggestions at once, and suggestions once shown are not held again on that visit (a draft replaced while held stays held and shows as it is then). Forgotten when he leaves today, at midnight and when the account changes. VoiceOver: `Suggestions ready`, then the button `Show` |
| Show | A plain system button (borderless) after `Suggestions ready`, in the accent colour, the held line's one action: draws the suggestions, the line he types in staying where it is. They are also drawn by themselves once 3 seconds have passed since his last typing (3.0 exactly), and at once when the app comes back from the background after those 3 seconds ran out. While his words wait to be merged with another device's (he composes), a release, by `Show` or the 3 seconds, comes with the merge: until then the line still says `Suggestions ready`. Disabled while any action of the screen is out; the 3-second release still comes then |
| 1 more open, 3 more open (N more open) | The fold of the to-dos today's draft lists but does not place (`native-phase-1.md` §13.5), a row of the page's list that is not a line of the page, at the end of the planning part: after the last row of the planning part's last block (before a divider closing it), after the suggestions placed there; with no heading and no to-do row on the page, at its start. Its words in the secondary colour, no mark, and the system's `chevron.right` at its trailing end, turned down while open; a tap anywhere on the row opens or folds it. Folded when the page opens; forgotten (folded again) when he leaves today, at midnight, when the account changes, and when its list empties. Drawn on today only, while the draft's line says the suggestions' count, `Couldn’t draft` or nothing at all (a draft with nothing to place shows the fold alone); not while `Preparing…`, and not while suggestions are held, unless it was drawn before they came. While a Retry is `Preparing…` the fold is not drawn, so suggestions that then arrive while he types hold the fold with them (it counts as not drawn before). While any action of the screen is out it neither opens nor folds. The line never counts it, and `Apply all` and `Dismiss` do not reach it. VoiceOver: one element `3 more open`, a button, read collapsed or expanded |
| Fix the bike, Thu 11/19 | A row under the open fold, one per to-do: as a suggestion is drawn, a dashed circle, the to-do's title in the secondary colour, under it the short date of the day it was made (or nothing), and at its trailing end the quiet `plus` button (44 by 44 points; from the accessibility text sizes under the words). `plus` plans the to-do for today (`plan-task` with today, no `from`), sent and waited for as `Bring back` is: nothing is drawn ahead, the to-do comes onto the page with the server's state and leaves the list then. While it is out its row is dimmed and every other control of the screen is held. A to-do that comes onto today's page another way leaves the list too. VoiceOver: `Fix the bike, Thu 11/19` (no word before it), the custom action `Add to today` |
| Add Fix the bike to today | The `plus` button's label (`Add <title> to today`), for Voice Control and Full Keyboard Access |
| Suggestion, Book the flights, Thu 11/19 | A suggestion's VoiceOver label: `Suggestion, <words>, <age>`, the age left out when there is none; a skipped one `Suggestion, Call the dentist, skipped Sat 11/21, Sun 11/22` (the days in full). Its custom actions are `Apply` and `Skip`, then, on a skipped carried one, its `Another day` choices (`Move to Sat, Nov 28`, `Move to another day`; the `Another day` row) |
| Events | The label row of the day's events rows (`native-phase-1.md` §14.7, the web's `event-rows-label`), on any day page with no top-level `Events` heading: footnote, secondary colour, where a to-do's words start, after the carried and brought rows (at the start of a page with neither); VoiceOver reads it as a header. With that heading there is no label and the rows follow the heading. At one position the draft's rows come first: the suggestions, then `N more open`, then the label and the rows. The rows are read when a state is drawn, never on a key. On a later day without a page (slice 1e.2, §16.8) the label leads every event of the day, at the start of the empty page under the header, each row's place another page's (`Thu, Oct 22 · Notes`, `Trip notes`; never `in …` or `on this page`): the web's `Events` section under `FutureDayState` |
| 10:30 AM, 3:00 PM, 12:00 PM, 12:15 AM, All day | An events row's time (the web's `rowTime`): hours and minutes always; `All day` in the tertiary colour for an event with no time |
| Standup with Lu, Untitled event | An events row's title: its line's words; `Untitled event` (tertiary colour) for none; in the secondary colour when its chip is on this same page |
| Thu, Oct 22 · Notes, Thu, Oct 22, Trip notes, Untitled, in Notes, on this page | An events row's place, under its title, after the `arrow.turn.down.right` symbol (the web's line-link icon), footnote, tertiary colour: another day page, with and without the line's section; a page that is not a day page, by its title (`Untitled` for none); this page, with and without a section (the web's `backLabel`) |
| 10:30 AM, Standup with Lu, Thu, Oct 22 · Notes | An events row for VoiceOver: one element, its time, title and place, no word before it; a button when its line is on a live day page |
| Lunch with Kathy · 10:30 AM Standup with Lu | The events line, the strip's first part, on today when today has an event: the `calendar` symbol and the first two events, each `10:30 AM Standup with Lu` (`3 PM` on the hour; the title alone when it has no time), joined by ` · `, on one line cut at its end; at the accessibility text sizes the words take the whole width after the symbol, on up to three lines, then cut (a word that fits on a line is never broken), with `+N more` and the chevron on a line of their own under them. A plain system `Label`, subheadline text, the words and the symbol in the secondary colour: quieter and a little smaller than the page's text, as on the web |
| Untitled event | An event in that line whose line has no words |
| · All day | Added to that line when today has exactly one event and it has no time: `Lunch with Kathy · All day` |
| +1 more (+N more) | After that line's words when there are more than two events, at the end of the line; at the accessibility text sizes on a line of its own under the words, at their leading edge, with the chevron. Never cut |
| `chevron.right` | After the events line only when it is a button: whenever today's live page is drawn (not above today's page being made, a day with no page or a page in Trash). A tap goes to the page's first events row (the `Events` label, when the rows are labelled) a third of the way down, tinted, the keyboard left as it is; with no row (every event in the page's own `Events` section), to that heading at the top, as in 1d.1. Small, in the secondary colour, never cut |
| Lunch with Kathy · 10:30 AM Standup with Lu, +1 more | The events line's VoiceOver label: one element, its words then `, +N more`; the button trait only when it is a button |
| DUE SOON | The label of the strip's second part (a system `GroupBox`): `Due soon` drawn in capitals (`.textCase(.uppercase)`), footnote semibold in the secondary colour, as the web's small label, so it does not compete with the page's headings. On today and any past day, and on a later day only when it has a page: every open to-do due or started by that day that has no row on that day's page, its words then its tag. Each row of `Due soon` and of `Not today` is at least 44 points tall with its content centred, as the web's rows; a tag under its words stays with them, closer to them than to the next row |
| PLANNED OR DUE THIS DAY | The label of the strip's part on a later day without a page (slice 1e.2, §16.8; the web's `future-day.tsx` heading): a system `GroupBox` labelled as `Due soon` is (`Planned or due this day` drawn in capitals, footnote semibold, the secondary colour), after the events line's place and before `Due soon`'s, shown only when the day has a to-do planned or due (the web's `getCalendarTasks`: with no live page, the open to-dos due that day). VoiceOver reads the label as a header, as it reads `Due soon`'s: the system's `GroupBox` hands its label as a header (read on the simulator, `LaterDayVoiceOverTests`, 1e.2 Task 7; `Due soon`'s drawing is unchanged). Its rows are the Calendar's (`CalendarTaskRowView`, not quiet): the `square` symbol, the words, the tag (`Due Sun`, red when passed), read as `Water the ferns, Due Sun` |
| Due today, Was due Mon, Start today, Due that day, Unscheduled | A `Due soon` or `Not today` row's tag, the web's `taskDateTag` (footnote, secondary colour, one line, at the row's end, or under the words when the two do not fit; the words wrap. At the largest text sizes a tag wider than the strip itself, such as `Not today · Due today`, wraps under the words rather than be cut). None is red: the strip does not mark a passed date, as on the web (a page's row does). A row whose tag is empty shows its words alone |
| Not today · Due today, Not today | The tag of a `Due soon` row for a to-do he set aside: `Not today · ` then its tag, or `Not today` alone when its tag is empty |
| Not today · 3 (Not today · N) | The title of the strip's last part, on today when a to-do is set aside: a system `DisclosureGroup`, folded when the page opens, its title in the secondary colour (a quiet control, as the day's ghost buttons; the system draws its chevron in the label colour, which neither the tint nor the foreground changes); the fold is forgotten when he leaves today or the list empties. Each row: its words and tag, then under them `Bring back` (the system's bordered button, its title in the label colour, not the accent) and the `ellipsis` menu in the secondary colour, a target of 44 by 44 points around its symbol (the symbol alone is 18 by 5, and a tap that missed it went to `Bring back`). A disabled control keeps the system's disabled look |
| Bring back | A `Not today` row's bordered button, under its words: plans the to-do for today (`plan-task` with today, no `from`), sent and waited for as a row's action is |
| Another day, Tomorrow · Fri 11/27, This weekend · Sat 11/28, Next week · Mon 11/30, Pick date… | A `Not today` row's menu (the `ellipsis` button, VoiceOver `More for <words>`): one section titled `Another day`, the web's options for the weekday (`This weekend` Monday to Thursday only), then `Pick date…`. A day plans the to-do there (no `from`). `Pick date…` opens the system's calendar a row's `Pick date…` opens (nothing selected, today the first that can be picked) from the menu's button: a popover on a wide screen, a sheet on the phone |
| File the taxes, Due today | A strip row's VoiceOver label: its words, then its tag (the words alone with no tag); `Bring back` and the menu are elements of their own |
| More for Fix the bike | A `Not today` row's menu button's VoiceOver label: `More for <words>` |
| Bring back Fix the bike | A `Not today` row's `Bring back` button's VoiceOver label: `Bring back <words>` (the words without the tag); the title on screen stays `Bring back`, and Voice Control answers to `Bring back` first, then `Bring back <words>` |
| Database, Page, Image, File, Button, Smart note, Synced block, Table, Code, Block | The names of placeholder rows |
| Today, Tasks, Calendar, Pages | The tab bar's tabs, the web's places in its order: the system's tab bar with its default appearance (the floating glass capsule on iOS 26). Symbols: `<day of month>.calendar` for Today (the account's today, `26.calendar` on the 26th; it changes at the account's midnight), `checkmark.square`, `calendar`, `doc.text` |
| Search | The system's search tab (`UISearchTab`), its own title and symbol, after the four; the system draws it apart, as the round button at the end of the bar |
| <place>, Not in the app yet | A tab whose place is not built yet: its symbol, its name and this line, centred, nothing to press |
| Tasks | The Tasks screen's title (slice 1e.1): the system's large title in the Tasks tab's navigation bar (`largeTitleDisplayMode = .always`), collapsing into the bar as the list scrolls; nothing else in the bar. Empty while `Loading tasks…` shows |
| Loading tasks… | The whole Tasks screen while there is no copy of the workspace yet: the screen's `UIContentUnavailableConfiguration.empty()` with this text alone, the title empty and the list hidden |
| Calendar | The Calendar screen's title (slice 1e.2): the system's large title in the Calendar tab's navigation bar (`largeTitleDisplayMode = .always`), collapsing into the bar as the list scrolls; nothing else in the bar. Empty while `Loading calendar…` shows; shown alone, the list hidden, until the first days of the account shown are worked out |
| Loading calendar… | The whole Calendar screen while there is no copy of the workspace yet: the screen's `UIContentUnavailableConfiguration.empty()` with this text alone, the title empty and the list hidden |
| Earlier, Later, Today | The Calendar list's first row (slice 1e.2), the web's order: `Earlier` ten days back and `Later` ten days on from the first day shown, `Today` back to today's ten; each shows its ten days from the list's top. `Today` is drawn only while the first day shown is not today, and keeps its place when it is not. `Earlier` or `Later` is disabled only where no date can be made |
| Nov 26 · Today · Thursday (· Tomorrow, · Yesterday) | A Calendar day's header (slice 1e.2): the month and day, the relative word when there is one (`Today` in the tint), the weekday in full. VoiceOver `Nov 26, Today, Thursday`, a heading and a button. A tap opens the day on the Today tab; on a later day with no page (drawn wholly in the secondary colour) it shows the prompt below instead |
| Today, Tomorrow, Yesterday, Mon … Sun; Wrote the plan · Called Lu | A Calendar day's card (slice 1e.2), when its page has written lines: the relative word, else the short weekday, over the page's first two lines (cut at 160 with `…`). VoiceOver `Today, Wrote the plan · Called Lu`, a button. A tap opens the day on the Today tab |
| Due today, Due Fri, Due tomorrow, Was due Mon, Start tomorrow · Due Sun 12/6 | A Calendar row's tag (slice 1e.2, §16.4), the web's `DateTag` with its page date today (`taskDateTag`, held by `dates/tags.json`): footnote, one line, at the row's end (under its words from the accessibility text sizes), the system's red when the Due date has passed; none for a to-do planned there with no date of its own; never `Unscheduled` (every row is planned or due that day). VoiceOver reads the row as one element, `Renew the passport, Was due Sat`. Seen on the simulator (`CalendarUITests`, 3748): `Was due Sat` red, `Due tomorrow`, `Due Wed` |
| Task history not shown yet., No page for this day · task history not shown yet. | A past day's row on the Calendar (slice 1e.2): the first when the day has a live page, the second when it has none; not tappable |
| Tuesday, Dec 1 hasn't happened yet; Cancel, Create page | The Calendar's prompt (slice 1e.2, §16.6), on a tap on the header of a later day with no page: the system's centred alert (`UIAlertController`, `.alert` style, no message), presented by the Calendar screen. Its title is the day screen's own sentence for that day, in the reader's language (`DayTitle.text`); the web's is `Tue, Dec 1 hasn't happened yet` in `en-US` (D29). `Cancel` (the cancel style) writes nothing; `Create page` (the default style, the alert's preferred action, drawn by iOS 26 as the filled capsule in the tint beside `Cancel`'s grey one, and above it at the accessibility text sizes) opens the day on the Today tab at once and makes the page there, its `Create page` showing the system's activity indicator, a failure its `Couldn't create a page · try again` (D32). A tap outside does not dismiss it (the web's dialog closes on its backdrop): only its buttons do. Another account shown dismisses it, and a `Create page` reached as the account changed does nothing |
| Today, Upcoming, Open, Not today | The Tasks list's first row (slice 1e.1): the four lists' segmented control, in the web's order; from the accessibility text sizes the pop-up button's title (the selected list) and its menu |
| Nothing planned for today., Nothing planned, starting or due after today., No open tasks., Nothing set aside. | A Tasks list's empty row, the only row under the control when that list is empty |
| Fri, Nov 27 (Tue, Dec 1) | An `Upcoming` date's header, the web's long form with no year |
| Do, Start, Due (Do · Due, Do · Start · Due) | An `Upcoming` row's label, in place of its tag; red under the tag's rule |
| · Not today | After an `Upcoming` row's label, for a to-do set aside |
| ↳ Clean the garage | A Tasks row's parent line, above its words, when no ancestor of the to-do is in the list |
| Blocked by Buy paint, Blocked by 2 | A Tasks row's line under its words (from the accessibility sizes, above the tag's line). From slice 1e.3b a control, its words and place unchanged (footnote, secondary, one line cut at its end below the accessibility sizes; from them it wraps, a button's words and a menu's label alike, and a line taken away by a reading keeps its height, D23): for one blocker whose line is on a live day page a plain button, for several a menu (a SwiftUI `Menu`, no indicator) of the blockers' titles in link order, an item whose line is on no day page disabled; one blocker that cannot open stays words. A tap opens the blocker's line on the Today tab (that day shown, the line a third of the way down and tinted at the day's first draw; `Couldn't find that line` when it is gone by then). Its target is at least 44 points tall, grown over the words' last line and the column's padding below, so nothing drawn moves. Never disabled: opening a line is not an action. VoiceOver meets it as its own element after the words: a button `Blocked by Buy paint`, a pop-up button `Blocked by 2`, or static text |
| Mark Buy paint done; not done, done | A Tasks row's circle's VoiceOver label and value |
| Actions for Buy paint | A Tasks row's `⋯` VoiceOver label |
| under Clean the garage | Before a Tasks row's words for VoiceOver, when the row has a parent line |
| Plan today, Bring back to today, Not today | The first item of a Tasks row's menu, context menu and custom actions: `Not today` when the to-do is planned today, `Bring back to today` in `Not today`, else `Plan today`; then `Another day` with its days and `Pick date…` |
| Plan today, Bring back, Not today; More | A Tasks row's trailing swipe: the first item with its short title, then `More` |
| Tomorrow · Fri 11/27, This weekend · Sat 11/28, Next week · Mon 11/30, Pick date…, Cancel | `More` in a Tasks row's swipe (slice 1e.1): the system's action sheet (`UIAlertController`, `.actionSheet`, default look) with the row's `Another day` items in the web's order and the system's `Cancel`; a popover from the row's trailing square (where `⋯` is drawn), from the middle of the list when the row is not drawn. Nothing destructive: a Tasks row has no `Cancel task`. Seen on the simulator (slice 1e.1, Task 11): iOS 26 draws this sheet on a phone as a menu of three rounded buttons over the list, with no `Cancel` button drawn (a tap outside cancels); it stands beside the row with its arrow at the row's `⋯` (the anchor's x is the list's own, since an open swipe slides the row's layout; retaken after the fix wave) |
| Repeat…, Repeat · Every week… | A Tasks row's third group (slice 1e.3a, §17.4): after `Another day`, untitled; from slice 1e.3b it holds `Blocked by…` (`Blocked by 2…` with blockers) then `Repeat…`, or the rule's words when it repeats (`Repeat · Every week…`, `repeatMenuLabel`); in `⋯`'s menu as a section of its own, in the context menu inline, as VoiceOver's last custom action, and in `More`'s sheet after `Pick date…` (D49: the web's Tasks has no swipe). It opens the repeat editor for the row's to-do. Matched on its action alone when chosen (its words change with the rule while the menu is open: a rule changed meanwhile still opens the editor); every other item is matched whole, title included. Not offered on a held row or while any action is out |
| Repeats every week | A Tasks row's repeat mark (slice 1e.3a, D46): a button, the `repeat` symbol at the footnote's size in the tertiary colour, its target the glyph plus 8 points each side wide and at least 44 points tall, beside `⋯` and level with the words' first line below the accessibility sizes; from them on the tag's line under the words (under the `Blocked by` line when the row has one, slice 1e.3b), after the tag (alone at the words' leading edge when there is none), so the words keep their column (beside `⋯` its target and `⋯`'s took some 146 of a 402-point row there; ruled in review). Its VoiceOver label is the repeat's name (`Repeats every 2 weeks on Mon, Thu`, …), its own element between the words and `⋯`, after the `Blocked by` line when there is one (slice 1e.3b); the words no longer say it. A tap opens the repeat editor, as `Repeat…`; disabled (the system's dimmed look) while the row's actions are held. Not drawn while a tick is held. The day page's mark (above) is unchanged until 1e.3c |
| On today | The Tasks screen's notice (slice 1e.1) after `Plan today`, `Bring back to today`, or today picked in a Tasks row's calendar: `plan-task` with today and no `from`. 8 seconds, with `Undo` while the server's slot holds it |
| Moved to Sat 11/28 | The Tasks screen's notice after a day of a Tasks row's `Another day`, or a later day picked in its calendar: the short form, as the strip's. The to-do leaves the lists it is no longer in with the state holding the answer; one planned today stays in `Today`, its first item `Plan today` again (D25: no `from` is sent, so today's row stays as history) |
| Not today — won’t carry over (· due Thu still tracked), Removed from Thu · still planned for Fri | The Tasks screen's notice after a Tasks row's `Not today`, the day row's words: it sends the day row's `not-today` with today and `onlyThisDay`; `Removed from …` when another device had planned it elsewhere meanwhile. 8 seconds, with `Undo` while the server's slot holds it |
| Undo, Undone, Can't undo · changed since, Couldn't undo · your text is kept, Not done · your text is kept | The Tasks screen's notice and its answers, as the day page's row's: `Undo` sends the server's `undo` and the to-do's rows are dimmed again while it is out; `Not done · your text is kept` when a Tasks action was not sent (the page it names has words that could not be saved first: the day it writes on, today's for `Not today`, or with no live page of that day the to-do's own; no connection; the row gone from the list, held by a tick, or its menu no longer holding the item, as with a menu left open across the account's midnight; the to-do left the list he chose in or its first item changed while his words went; a day picked in its calendar that is before today by then; or something presented), failed or was refused. A choice made while another action is out anywhere in the app says nothing (the row's actions are drawn held then); nothing is said under an account other than the one it was made under, nor once he has left the Tasks screen (the answer's notice and its `Undo` are not shown, so they hold no slot); a notice already offering `Undo` when he leaves keeps it only for its time, and with VoiceOver on, where it has no time limit, gives that `Undo` up as he leaves, so it holds no slot while he cannot see it |
| Repeat; Take out the bins (Untitled); Done | The repeat editor's navigation bar (slice 1e.3a, §17.5): the title `Repeat`, iOS 26's own subtitle the to-do's words as stored (`Untitled` when blank), and one plain bar button `Done` at the trailing side, the web's quiet link (D38: not the system's prominent `.done` checkmark). `Done` is always enabled, and ends `Every`'s editing too |
| Repeat; Off, Daily, Weekly, Monthly, Yearly | The editor's first row, always shown: a SwiftUI menu `Picker` (a pop-up button) with the web's values in its order. The value shown, chosen again from this menu (or `From`'s, or `Ends`'s), sends nothing, as the web's `<select>` (seen on the simulator, Task 9: `Weekly` again had dropped a weekly repeat's weekdays) |
| Every; Every how many; day, days, week, weeks, month, months, year, years | The editor's second row, when it repeats: a text field with the number pad (its accessibility label `Every how many`), then the unit, plural unless 1 (`unitOf`) |
| Done | The number pad's keyboard toolbar (D50: the web's number field has none; the pad has no Return): ends `Every`'s editing |
| S, M, T, W, T, F, S; Sunday … Saturday; On these days | The editor's weekday toggles, when it repeats weekly from its day: seven SwiftUI `Toggle`s in the `.button` style, the week's first day first (`weekStart`), each the weekday's first letter, its accessibility label the full name; the group `On these days`; the last one on disabled. A row while they fit; from the accessibility sizes two lines, four then three (D48, `ViewThatFits`) |
| From; Its day, When it's done | The editor's `From` row: a menu `Picker` |
| Ends; Never, On a date; Ends on | The editor's `Ends` row: a menu `Picker`; with `On a date`, a compact `DatePicker` labelled `Ends on` offering days from the later of the repeat's own day and today (D47) |
| Next Mon, Dec 7; Next Sun, Nov 29 if done today; Next Wed, Nov 24, 2027; Ends after this one | The editor's section footer (the system's footnote), when it repeats: `nextLine`, the year only when not today's |
| Repeats every week, Repeats every 2 weeks on Mon, Thu, Repeats every 5 days, from when it's done, Repeat off | The Tasks screen's notice after a repeat change: the server's receipt; for an `already-applied` answer, which has none, the same words composed from the rule sent. 8 seconds, with `Undo` while the server's slot holds it; under the sheet's dimming while the sheet is up, its `Undo` reachable once the sheet goes (D36). A refused or failed change says `Not done · your text is kept` (D42: the web says the server's words), and so does a change whose to-do is no longer open, or has neither words nor a repeat, once his words are handed over |
| Blocked by…, Blocked by 2… | A Tasks row's third group (slice 1e.3b, §17.4): before `Repeat…`, `Blocked by…`, or the count of its links (`blockedByLabel`); in `⋯`'s menu, the context menu, VoiceOver's custom actions and `More`'s sheet (after `Pick date…`, before `Repeat…`). It opens the blocker picker for the row's to-do. Matched on its action alone when chosen, as `Repeat…` (R6: a link made elsewhere while the menu is open still opens the picker) |
| Blocked by; Fix the bike (Untitled); Done | The blocker picker's navigation bar (slice 1e.3b, §17.6): the title `Blocked by`, iOS 26's subtitle the to-do's words as stored (`Untitled` when blank), one plain bar button `Done` (D38), as the repeat editor's |
| Search; Search Blocked by; No options yet | The picker's search field (a `UISearchController` stacked under the title; its Cancel is the system's), its VoiceOver label, and the words shown when the to-do has nothing to offer and nothing is typed. A query with no match is an empty list, no words |
| Waits on this one, Would make a loop through Order tiles (deleted), Would make a loop through a to-do (deleted) | An option that would close a loop: greyed (the tertiary colour) with its reason, not tappable. The row is the system's value cell: the reason stands at the row's trailing end on the words' line (seen so on the simulator's screen for `Waits on this one`, slice 1e.3b's Task 8), not under the words |
| Blocked by Buy paint, Unblocked, 2 blockers taken off, Blockers changed | The Tasks screen's notice after the picker: the server's receipt; for an `already-applied` answer, which has none, the same words composed from the change sent (the one added's title from the reading the picker showed). 8 seconds, with `Undo` while the server's slot holds it, said once the sheet has gone. A refused or failed change, one whose to-do is gone by then, or one the app-wide gate refuses says `Not done · your text is kept`; closing it with nothing changed (nothing ticked, or a tick taken back) sends nothing and says nothing |
| Task, Bullet List, Heading 2, Heading 1, Heading 3, Quote, Numbered List, Body, Separator | The rows of the `/` list at the caret (slice 1f.2), in this order, titles only: the web's `/` menu (`slash-items.ts`). VoiceOver reads each title as the row's label |
| 9 choices, 1 choice | Spoken by VoiceOver once when the `/` list opens (slice 1f.2): the count of rows listed, refused ones included; never shown. From slice 1f.3b also when the `@` list opens, counting its date rows (`4 choices`, `1 choice`) |
| Thu, Nov 26, Fri, Nov 27, Tue, Jan 5, 2027 | A date row of the `@` list (slice 1f.3b): the web's `pickerLabel` of its day against the page's day (today's on a page with none). VoiceOver reads it as the row's label, and while the list shows it the line offers it as a custom action of that name |
| Today, Tomorrow, in 2 days, in 3 days, 6 days ago, All day, 3:00 PM | A date row's badge (slice 1f.3b), from a visible width of 900 points only (the web hides it under 900 px): the four days' `relativeDay`, or one date read's `rowTime`. Drawn as the row's trailing value; VoiceOver reads it as the row's value |
| Keep typing a date, Nov 20 · Fri · 3pm | The `@` list's hint row (slice 1f.3b), not a choice: the system's subtitle cell in its disabled state, read by VoiceOver as static text, its label the title and its value the line under it. Spoken alone as the announcement when the list opens on it |

The sign-in lines are the web's (`src/routes/sign-in.tsx`).

## Views built because the system has none

The page's cells, in `native/Packages/DaythreadEditor`, all list cells:

- **Text** (paragraph, heading, bullet, numbered, quote): the system's text styles in the user's Dynamic Type size;
  a bullet or number is a drawn image in a column set by the widest number; a quote adds a separator-coloured bar.
  On a day page the words are a system text view (TextKit 2, not scrolling, no inset of its own) lying over the
  row's label, with the system's caret, selection, autocorrection, dictation and input methods; the keyboard is the
  system's default. The line being typed stays above the keyboard, also when the text size changes while it is up.
- **To-do:** a system button holding an SF Symbol (`circle`, `checkmark.circle.fill`, `xmark.circle`, changed with the
  symbol replace transition), at least 44 points square, level with the middle of the words' first line at every size
  (as on the web, whether the words wrap or marks lie under them), and the text; a finished one in secondary colour, struck
  through. It keeps the system's pressed look; one that cannot be ticked keeps its status's colour, not the system's
  disabled grey, since a cancelled to-do's `xmark.circle` is its status, not a control turned off.
  - **The marks line** (slice 1c) is not a view of ours: it is the list content configuration's secondary text, so
    the system places it under the words, with its own spacing, margins and wrapping at every text size. Footnote in
    the secondary label colour, a passed date tag in the system's red, the repeat mark the `repeat` symbol as a text
    attachment, ` · ` between marks, `Blocked by …` after a line break. The cell picks the marks for its own horizontal
    size class, so a rotation or a resized window redraws them without new rows. The words keep the first line and
    their width. Two parts are controls (slice 1e.3c): the repeat mark asks for the repeat editor, and the `Blocked by`
    line opens its blocker's line (one, on a live day page), the system menu of its blockers' titles, one item each in
    link order, an item whose line is on no live day page disabled (several), or is words (one whose line is on no live
    day page, a document page's included, as on Tasks). Each is a clear control laid over the label, which
    keeps drawing the marks, placed from a replica of the label's layout; its touch area is its part grown toward 44
    by 44 within the band under the words, never over the words, the circle, the plan button or the other (with both,
    they meet midway), and no row grows for it. Neither takes the caret or the keyboard; while held its part is drawn
    in the tertiary label colour; the pointer takes the part's shape. A tap anywhere else on the marks still puts the
    caret in the words. A row with no marks has no secondary text and is drawn as before. VoiceOver reads the row as
    the circle, the words, the marks, the repeat mark, then the `Blocked by` line.
  - **The row's actions** (slice 1c) are the system's: the list's trailing swipe, the circle's own menu, the edit
    menu for ⌘/, VoiceOver custom actions on the words. Besides the marks line's two (above), the one control added
    to a row is the reference row's `Plan for today` button, placed on the cell as the circle is, with the content's trailing margin (from the
    accessibility sizes its bottom margin) widened by its size so the system lays the words and marks out clear of
    it; it takes its own touches, and a touch on the
    marks line away from the repeat mark and the `Blocked by` line goes to the words (the caret at their end). While an action is out, its row's words and marks are
    drawn in the tertiary label colour, in place.
- **A jump to a row** (slice 1d.3a; a line or a guest): the list scrolls, not animated, so the row's top is a third
  of the way down what it shows (under its top inset, above its bottom safe area; the keyboard not counted), as far
  as the content allows, as the web's `jumpToBlock`; it stays there while the header above the page changes height,
  and only while no line has the keyboard (his typed line wins). The keep ends when he drags, a tap on the status bar
  takes the page to its top, any animated scroll that is not the jump's own ends (the Today tab tapped again,
  VoiceOver's or the keyboard's scroll), a line takes the keyboard or holds it at a header change, the list scrolls by
  itself (to his caret, to a line given the caret, or keeping his line as guests come), another scroll to a row,
  another page or another account's page of the same id, or the row leaves the list (it is not kept again if it comes
  back); then a header change keeps his typed line, as before. The row is then
  tinted: the accent colour at 0.15 opacity over the row's frame, fading out over 1.5 seconds (ease out), as the
  web's `block-flash`; with Reduce Motion it shows for 1.5 seconds and goes, with no fade. It takes no touch, follows
  its row when the rows above it change, and goes with its row if the row leaves the list; a redraw of the row does
  not cut it short; a second tint replaces the first. VoiceOver is told the layout changed, pointed at the row.
- **The grip** (slice 1f.1; the web's `editor-touch-handle`): a 28-by-44 control holding the system's
  `line.3.horizontal` symbol at its default size in the secondary label colour, with no backing, shown only on the line
  that holds the caret while lines drag (never on the Mac). It stands at the row's trailing edge inside the safe area
  (leading of the reference row's `Plan for today` while that button stands beside the words; the leading edge, right
  to left), centred on the caret's first line, and takes no room: no row grows or rewraps for it, so on a line that
  fills its row it lies over the last letters and the caret, as the web's handle does on a phone. A press on it lifts
  the caret's line (the system's lift); a tap does nothing, and a second tap at the very end of that line lands on it
  and does nothing: the caret does not move.
  It is not in the lifted preview and no grip stays on the row while held. VoiceOver reads `Drag current section or
  block, button` after the line; it has no action. It does not grow with the text size.
- **The drop line** (slice 1f.1, D71; the web's `.editor-drop-line`): while a lifted line is held over a place it can
  land, a 2-point line in the tint (Thread Blue) across the list at that place: from where a row at the landing's
  depth starts its marker (the rows' content margin plus 20 points a level, read from a shown row, so it follows the
  text size and the safe area) to the list's trailing layout margin, on the screen's pixel grid, mirrored right to
  left. It lies at the top of the row the line lands before, or under the last row nested in the one it lands after.
  Rows do not slide apart. It is drawn over the rows but under the system's lifted preview, a full-width see-through
  band, so where the finger holds it is seen through the preview, pale (in dark, a dim blue). It follows the
  autoscroll, goes when there is no landing (over the held rows themselves) and when the finger lifts; it takes no
  touch and VoiceOver does not read it. The rows that move with the lifted one (a heading's section, a line's nested
  lines) are drawn at 0.35 opacity until the drag ends, the lifted row itself dimmed by the system.
- **The chip** (slice 1f.3a, D80; the web's `.page-ref.date-ref`): a date chip in a line is one character of the text
  view, drawn as a pill: a rounded rectangle of radius 4 in the tertiary system fill, 4 points of padding each side and
  none above or below, so the pill is as tall as the words' line, to the pixel below (a line holding one among words
  is as tall as one without, and the caret beside it is the line's height; at the accessibility sizes a line holding
  only a pill, wrapped onto it, is a point taller than a wrapped line of words, which takes the font's negative
  leading); the `calendar` symbol at the words' font, small scale, in the secondary label colour, then 3 points, then
  the chip's label (`Today`, `Tomorrow`, `Thu, Nov 20`, the year off the page's, then ` · 3 PM`) in the run's own font,
  colour and strike, so a finished to-do's chip dims with its words and its label is struck once (the symbol and the
  fill are not, as the web strikes only the chip's words), and a heading's is the heading's size. The symbol stands on the leading side (the right, right to left).
  The label is read against the app's today, so it changes when the day turns. A pill never wraps: it moves to the next
  line whole, and one wider than the line is cut to the line's width with `…`, the symbol kept. Copy and cut keep the
  stored words (`@Nov 20 3pm`); VoiceOver reads the line with each chip as its label (`Call Tomorrow · 3 PM`). Its
  pictures are kept, so drawing the same pill again, and typing in its line, draw none.
  A tap on the pill opens its day, as a blocker's line opens one: what he composes is committed and the keyboard put
  away first, and the caret is not moved into the pill's line. A tap on a chip of the day shown does nothing, nor does
  one while a row's action is out or a sheet is up or coming. A long press on the pill offers no image's menu (no Copy
  Image, no Save to Camera Roll) and lifts no pill of its own: the line's text gives a drag that begins on a chip
  nothing to carry (a page reference's token and words drag as the system drags them). His selection holding a chip or
  a page reference drags what copy carries, its stored words (`@Nov 20 3pm`), never the pill's picture. In a
  line without the caret the press lifts the row, as one on its words does: dragged, the row moves and the page is
  saved; let go where it was, the caret goes to the line's start. In the line holding the caret the press is the
  text's: dragged, it moves the caret to the line's start; held still and let go, it opens the day, as a tap does.
  VoiceOver opens the day from a custom action on the line, one per day its chips name (none for the day the page
  shows, whose chip opens nothing), in their order, after the row's own actions, named by the day (`Thu, Nov 20`, the year when not the page's), not the
  pill's label: a to-do's own `Tomorrow` action moves it. On the Mac the pill is drawn as on the iPhone, the pointer
  is the text's I-beam (no hover effect), and a click on it goes through the same action as the tap; no key opens a
  chip.
- **The list at the caret** (slice 1f.2, D77 with the plan's Corrections 13 to 15; the web's `/` menu): a panel the
  page owns, laid over the rows at the `/`, at every width (on the phone too; never a strip on the keyboard). It is
  placed as the web places its menu (`suggestion-menu-placement.ts`): 10 points under the words from the `/` to the
  caret, its leading edge at the `/` (its trailing edge, right to left), shifted across to stay inside the screen and
  10 points clear of its left and right edges whenever it fits (R21; the web's `shift()` keeps no padding); above
  them instead when less than 300 points are left below (down to the keyboard's top, 10 points short of it) and more
  are left above. Under a width of 900 points it takes the web's phone figures, `min(280, width - 40)` wide and at most
  `min(380, half the visible height)` tall; from 900 the desktop's, 280 wide and at most 420 tall; never taller than
  600 nor than the room it is given. At the accessibility sizes it is up to 360 wide and holds at least two and a half
  rows (on a phone still at most half the visible height). It is laid out in the list's content, so it moves with its
  line as the page scrolls, and is placed again at each scroll and each layout (a width or keyboard that changes); no
  scroll closes it, and it changes no inset or offset of the page. Its own list never answers a tap on the status bar
  (`scrollsToTop` off), so that tap still scrolls the page to its top while the panel shows. When it opens with more rows than it shows, its
  scroll indicators are flashed once, the system's hint that there is more (R22); never at a later keystroke, a
  redraw, or when every row shows. Look: the notice's material
  (`UIBlurEffect(style: .systemMaterial)`), a 13-point corner, a 1-pixel border in the separator colour, a shadow of
  black at 0.15, radius 12, 4 points down. Rows: a system list (plain, no separators, clear), each row
  `UIListContentConfiguration.cell()` with the item's title only (no icon, no group label), the system list cell's
  height (52 points at the default size, measured: not the web's 44), a row that cannot be picked drawn in the
  system's disabled state, the highlighted row in the system's selected look. It never becomes first responder: the
  line keeps the keyboard and its marked text. A tap on a row that can be picked picks it (a refused row takes no
  tap): words being composed are committed first, then the `/` and everything after it up to the caret are removed;
  a line left with no words becomes the picked kind in place, one with words keeps them and the picked kind is a new
  empty line right after it; a separator takes an empty line's place (or goes after a line with words) and the caret
  goes to the empty line after it. The list closes, the caret goes to the start of the line changed or made, the
  keyboard stays up, the line's undo is emptied, and the page saves the pick once, as a Return does (with words being
  composed, the commit is saved first and then the pick: two saves). Keys, while it
  shows rows and nothing is marked: Return picks the highlighted row as a tap does (with every row refused it does
  nothing, and the list stays: no new line under a list he is looking at), also with the `/`'s line scrolled out of
  view, as the web's menu picks on Enter wherever the page is scrolled (R26); ↑ and ↓ move the highlight to the next row
  that can be picked, wrapping, the caret staying where it is; Escape closes the list and keeps his words (it is a key
  only while the list shows). While words are being composed the keys are the input method's (Return only commits).
  While the query lists nothing (the list hidden) and once it is closed, every key is the line's: Return splits it.
  VoiceOver: the list's opening is announced once with the count of rows listed (`9 choices`; the list always opens
  with all nine, so only `9 choices` is heard today), and nothing more is said as he filters; no screen or layout
  change is posted, so VoiceOver stays on the line. The panel is read where it sits on the page (measured: the page's
  rows are read by their frames, top to bottom), so above the line it comes before the rows it covers; so that a pick
  never depends on that order, the line offers each row that can be picked as a custom action while the list shows
  rows, named by its title, before the line's own actions and its chips' days (also while he composes: the pick
  commits his words first). Each row reads its title and is a button, a row that cannot be picked is also not enabled
  (and has no action on the line), and the highlighted row is selected. Sizes: the rows are the system list cell's at every text size (93.33 points at the largest accessibility
  size, measured); a title that wraps there (`Numbered List`, two lines from the third accessibility size in 280
  points, at the largest in 350 and 360) makes its row taller, and the panel's height comes from the rows as laid
  out, under the same caps. A change of the text size while it is open measures the rows again and places it again.
  The `@` list (slice 1f.3b; the web's date list, `date-items.ts`) is the same panel, placed the same way, at the `@`.
  It opens when he types `@` or `＠` in any line he can type in, a to-do's included, at the line's start or after
  anything but a letter, a digit or one of `. _ % + - @ ＠` (a chip before it counts as no letter), or when a
  composition commits one; a composition that commits an `@word` which reads, or may still read, as a date (`＠明天`)
  opens it over that word. Pasted words, a change from outside, marked text, an undo or a redo open nothing; opening
  it closes the `/` list, and a `/` typed in its query is the date's. It reads the words from the `@` to the caret
  against the page's day (today's on a page with none): with nothing typed, four rows, the page's day and the three
  after it (`Thu, Nov 26`, the year only when not the page's); with a date read, that one row (`Fri, Nov 27`); on the
  way to one (`Nov`, `11/`), and while words are being composed, the one row `Keep typing a date` over
  `Nov 20 · Fri · 3pm`, the system's subtitle cell in its disabled state, never highlighted and never picked. From a
  width of 900 points a date row also shows its badge as the row's value, as the web does (none on a phone or an iPad
  in portrait); a width that crosses 900 points with the list open shows its rows again, with or without their badges.
  Once the words can no longer become a date (`@brian`) it closes and his words stay; it also closes by the `/` list's
  rules (the caret out of the query or the line, a selection, the `@` gone, editing ended, another page). A date row
  is measured as itself, as every row of the list is, once: a date shown again measures nothing, and the heights kept
  are capped at 256 (past it they are all forgotten and measured again as they show). So the panel is as tall as its
  rows, a wrapped title with its badge included. One measuring list is kept while a list shows, for the traits and
  width it was built at, and loaded afresh each measure. A redraw of the page reads the dates again (a new today, new
  badges).
  The panel draws over the tint and the line that shows where a held line lands.
  A date picked (a tap on its row; the hint takes no tap): nothing is picked while words are being composed (the list
  shows the hint alone then); a pick asked for then commits them and picks nothing, the list showing what the
  committed words list (or closing, when they leave no date, `@frix`). Words waiting to go in (a paste) go in first,
  and the row picked is read again from the words then in the line: when it is not the row he picked, nothing is
  picked and the list shows the rows the words now list. Then the `@` and everything after it up to the caret become
  the date chip exactly as the web writes it (`dateMention`, its `eventId` a new id made at the pick, its `date`, its
  `time` or `""`), followed by the words the reading did not use, with a plain space between when none is there
  (`chips/made.json`). The chip keeps the line
  and its kind (a to-do stays that to-do): only that line is drawn again, its pill shown at once, the caret after the
  chip and its words, the keyboard up. The list closes and the page saves the pick once (with words being composed,
  the commit first: two saves); nothing of the list is saved before the pick. The line's undo is emptied at the pick,
  so an undo never puts `@tomorrow` back over a chip the page holds; what he types after it can be undone as before.
  VoiceOver at the `@` list: its opening is announced once with the count of date rows (`4 choices`, `1 choice`), or
  `Keep typing a date` when it opens on the hint alone (a composition that commits `＠12月`); nothing is said as the
  query changes, and no screen or layout change is posted, so VoiceOver stays on the line. Each date row reads its
  title, is a button, and the highlighted one is selected; at the web's wide figures (from 900 points) its badge
  (`Today`, `in 2 days`, `3:00 PM`) is its value, read after the title, and under them it has none. The hint is
  static text, read as `Keep typing a date` with the value `Nov 20 · Fri · 3pm`, never a button. While the list shows
  dates the line offers each as a custom action named by its title (`Sat, Nov 28`), before the line's own actions;
  performed, it picks that row as a tap does, and only while the list still shows the rows it was offered with. The
  hint offers none. For both lists the actions are made once for the rows shown: VoiceOver asking again while the
  rows are the same gets the same actions. At the accessibility sizes a date title that wraps (`Thu, Nov 26` takes
  two lines at the largest size in 350 points, 160.67 points a row, measured) makes its row taller and is never cut;
  the panel takes the `/` list's caps (on a phone 380 points at most, two and a half one-line rows at least), so there
  it shows about two and a third such rows and scrolls.
- **The formatting bar** (slice 1f.4, D86; the web's phone bar, F16, less Comment and the dot): on the phone, one
  system `UIToolbar` shared by every line, held in a plain view that is the input accessory of the line that has the
  keyboard, so it stands on the keyboard's top and comes and goes with it (the keyboard holder carries the same bar
  while a row is rebuilt, so it stays shown through a change of kind). Plain bar items with the system's look, in this
  order: `Line style` (`textformat`), `Insert block` (`plus`), `Outdent` (`decrease.indent`), `Indent`
  (`increase.indent`), `Undo` (`arrow.uturn.backward`), `Redo` (`arrow.uturn.forward`), `Hide keyboard`
  (`keyboard.chevron.compact.down`); symbols only, at the medium symbol scale, each item labelled with the web's
  `aria-label`. Items with no space between them share one of the system's glass capsules, a flexible space between
  capsules. The toolbar sets its capsules at their natural width, centred, and does not shrink them, so the bar keeps
  the default text size at every text size (its view's `maximumContentSizeCategory`; at the accessibility sizes a long
  press on an item shows the system's own large-content viewer with its symbol and label) and its capsules are chosen
  from the width it is laid out at in its window, never at a keystroke: `[Aa +] [outdent indent] [undo redo] [hide
  keyboard]` from 398 points (390 wide), `[Aa + outdent indent] [undo redo] [hide keyboard]` from 390.34,
  `[Aa + outdent indent undo redo] [hide keyboard]` from 382, one capsule from 377.34, one capsule at the small symbol
  scale (360 wide) from 368, and below 368 (Display Zoom's 320 and 347) five items, `[Aa + outdent indent] [hide
  keyboard]` (270 wide), Undo and Redo left out: the seven cannot be drawn narrower by the toolbar's own means, and
  the system's undo gestures and the hardware keys remain (P28). Every capsule is at least 4 points from the window's
  sides at every width from 320 points. Aa opens a menu
  of the eight line styles (`Body`, `Heading 1`, `Heading 2`, `Heading 3`, `Bullet`, `Numbered`, `To-do`, `Quote`),
  the line's own checked, the others off where the page would refuse them; `+` opens the `/` list at the caret with
  nothing typed, off in a to-do and over a selection. Outdent and Indent are off where the page would not nest or
  unnest the line (read when the caret enters a row and after the page is drawn again, never at a keystroke), and act
  as Shift-Tab and Tab; Undo and Redo are the focused line's own undo, off when it has nothing to undo or redo (a change
  of kind, a style, a chip, a split or a join empties it, D88, D97); Hide keyboard ends editing. Each item commits words
  being composed first. The keyboard's top counts the bar, so the list at the caret stands above it. On iPad no
  accessory: Aa and `+` go in the keyboard's shortcuts bar after the system's leading group, Outdent and Indent before
  its trailing group (the system's undo, redo and paste stay), placed before the line takes the keyboard. The Mac has no
  bar: its Format menu holds the eight line styles and the five text styles (D87).
- **Separator:** one hairline in the system's separator colour.
- **Placeholder:** a `rectangle.dashed` symbol and the block's name in secondary colour.
- **Guest row** (slice 1d.2a; today's draft's suggestions): a list cell that is no line of the page. The system's
  list content configuration lays it out as his row of that kind (the words where his words start, the small text
  as its secondary text); over it the words in the secondary colour, the kind's mark drawn dashed (circle, dot, or
  none), and its buttons on the cell, with the content's trailing margin widened by their size. The caret never
  enters it; it is not saved, copied or dragged. Guests that come, go or change while a line holds the
  keyboard do not move that line on the screen, and a line being composed in is not touched. A guest tapped as a
  whole (slice 1d.3a) takes the list's own highlight while it is pressed (the list's selection, with the system's
  list cell background: its colour and timing), and is let go of at once, so nothing stays selected; a guest with
  only buttons, and every guest while the actions are held, takes no highlight. A line is never highlighted or
  selected: its touches are its text view's.
  - **A guest's inks** (slice 1d.3a): the host names the ink of its words and of its small text, each the label,
    secondary label or tertiary label colour (a suggestion's are both secondary, as before); a guest whose action is
    out draws everything in the tertiary colour. The small text may be led by a system symbol (a text attachment at
    the footnote's size, then a space, in the small text's ink): it stays one attributed string, the content
    configuration's secondary text, never split, its end left free.
  - **An events row** (slice 1d.3a; a guest with a leading text column): no mark; the time (`10:30 AM`; `All day` in
    the tertiary colour) starts where a to-do's words start, in body text with tabular figures, secondary colour, in
    a column as wide as the widest of `12:00 AM`, `12:00 PM` and `All day` at the text size, so the rows' titles line
    up and the time is never cut; the title starts 8 points after the column (the web's `column-gap`), on the time's
    baseline, in the label colour (secondary when its line is on this same page; `Untitled event` tertiary), and
    wraps under itself, never under the time. From the accessibility text sizes (where a guest's buttons go under its
    words) the time is on a line of its own above the title, starting where a to-do's words start, and the title and
    the place take the whole words column under it: the column beside the title would leave the title one letter
    wide. Under the title, in its column, the place (`Thu, Oct 22 · Notes`, `in Notes`, `Trip notes`) in footnote,
    tertiary colour, led by the `arrow.turn.down.right` symbol (the web's line-link icon). A tap opens its line (a
    button to VoiceOver), read as `10:30 AM, Standup with Lu, Thu, Oct 22 · Notes`.
  - **The label row** (slice 1d.3a): `Events`, footnote in the secondary colour, starting where a to-do's words
    start, with no mark, no tap, no highlight and no actions; VoiceOver reads it as a header. Only the to-do circle's
    width is reserved before it, not its height, so at the accessibility sizes the row is as tall as its words and the
    content's margins; at the smaller sizes it is the list's own minimum row height, as every line is.
  - **A guest's menu button** (slice 1d.3b; a suggestion's `Another day`): a plain system button at the end of the
    small text, its title in the footnote at the text size in the small text's ink (tertiary while dimmed), with the
    system's pop-up indicator; it opens its menu (`Move to`) on a tap and is disabled while the actions are held. The
    small text stays one attributed string: a clear text attachment as wide as the title keeps the button's place at its
    end, and the button sits on the cell over that place (found through the content's secondary text layout guide and a
    TextKit copy of the same text). After the words when both fit (`skipped Sun, Mon · Another day`, the row no taller);
    on a line of its own under them when not, with no dot (the row one footnote line taller); when the title is wider
    than the column (the largest sizes on a narrow screen) it wraps on lines of its own at the column's width, never
    cut. Its line breaking is by word with no strategy of the system's, so the label and the copy agree. Its touch
    target is the title grown to 44 by 44 points where the row has room, inside the row, and never over `checkmark` or
    `xmark`. The row stays one VoiceOver element, read as before; the menu's items are its custom actions after the
    buttons' (`Move to Sat, Nov 28`, `Move to another day`), and the button's own label (`Another day`) is for Voice
    Control and Full Keyboard Access. Placed again only when the text, its frame, the row's size or the text size
    changes: a keystroke lays nothing out for it. A host anchors a popover on its title (`sourceRect(ofGuest:)`). A
    guest tapped whole has no menu. Right to left is not supported for the menu button in this slice.

The strip above a day's page (`DayFactsView`, in `native/Packages/DaythreadUI`, slice 1d.1), the one SwiftUI view on
the day screen, under the title's stack in the page's header, so it scrolls away with the title:

- **Parts:** SwiftUI's stock parts, configured, never restyled: a `Label` (the `calendar` symbol) in a plain `Button`
  for the events line, a `GroupBox` titled `Due soon`, a `DisclosureGroup` titled `Not today · N` with a bordered
  `Button` and a `Menu` under the `ellipsis` symbol on each row. Each part is absent when it has nothing; with
  nothing at all (no facts and no draft's line) the strip is hidden and takes no room. Quiet, as the web's: nothing
  in it is drawn in the accent colour but the draft's line's one primary action, `Apply all` (or `Show` while the
  suggestions are held: never both) (the tint is set to
  the label or secondary label colour, a configuration of the system's parts). The draft's line (slice 1d.2a) is its
  first row, above the events line: secondary words, plain system buttons, the system's small progress view. Spacing
  between the parts is SwiftUI's default; a row of `Due soon` or `Not today` is at least 44 points tall (8 points of
  air above and below its words); the header's own system spacing lies between the title's stack and the strip.
- **Width and height:** the header's full width inside its margins (the page's lines start where it starts), at
  every width; no padding of its own. Its height is its own, at every text size: a row's words wrap, a tag never
  does and goes under the words when the two do not fit. Every change of its height (the fold, a row coming or
  going, the text size) lays the page's header out again on the run loop's next turn, and while a line holds the
  keyboard that line stays where it is on the screen.
- **While an action is out** (a row's or the strip's, or an Undo; and while today's page is being made): every button
  and menu of the strip is disabled, and the acting row's words are in the tertiary colour. While any action is out,
  on whatever day is shown, the page's rows offer no swipe. The fold itself stays usable: opening or closing
  `Not today` sends nothing.

The notice (`NoticeView`, in `native/Packages/DaythreadUI`; `native-app.md` §9 rule 3), the one line of words that
says what a row action did:

- **Look:** a floating surface of the system's material (`UIBlurEffect(style: .systemMaterial)`; not the glass,
  which on the device's screen let the rows beneath read through the words) with the system's capsule corners, capped at 560 points and centred, with a 16-point gutter on a phone.
  The words are footnote text in the label colour, they wrap at any text size (the button goes under them from the
  accessibility sizes), and `Undo` is a plain system button at least 44 points high. No colour, font, shadow or
  radius of its own.
- **Place:** on a phone (compact width, or compact height on its side), directly under the status bar, as the web's
  phone notice sits: its top 8 points under the window's top safe-area inset (the status bar or the island), over the
  navigation bar's band, whose previous and next-day buttons it covers while it shows; the day's title and the
  first rows of a page at its top stay uncovered. The day screen holds it above its navigation bar for that. At
  regular width (iPad, Mac) one system spacing under the navigation bar, never over its items. Only its surface takes
  touches; the rest of the screen is the page's. It never becomes first
  responder, so the keyboard and the caret stay as they were.
- **Time:** one at a time, a new one replaces the one showing. It leaves after 8 seconds, `Skipped` after 10, `Undone`
  after 4, a failure after 6, or when swiped up (also VoiceOver's escape gesture). A tap on the words does nothing.
- **VoiceOver:** the words are announced when shown; while the notice has `Undo` it does not leave on a timer, and
  once `Undo` is spent or withdrawn its time runs from then. The words are an accessibility element that carries
  `Undo` as its custom action, and the button is an element of its own, so Voice Control and Full Keyboard Access
  reach it. A button that is withdrawn, or used once, never comes back. Because it does not time out while
  VoiceOver runs and `Undo` is offered, on a phone it stays over the previous and next-day buttons until `Undo` is
  used or withdrawn or the notice is dismissed (VoiceOver's escape gesture, or a swipe up).
- **When `Undo` is there** (slice 1c): only while nothing of his waits to be sent (no draft, no queued tick, no
  words on their way to the engine) and the copy says the server's one Undo slot is that action's at the copy's own
  revision. It is withdrawn the moment that stops (he types, he ticks, another device's change or the day's new page
  takes the slot, another row action starts), and the notice's words stay until their time. While an action or an
  Undo is out, its row is dimmed and no other row action runs. A draft's skip (slice 1d.2a) is the exception: its
  `Undo` is `reopen-draft`, which the server checks against what changed since rather than the slot, so it stays
  until the notice goes or another action starts.
- **A second control, `Move to`** (slice 1d.3b; the `Skipped` notice of a skip that set aside a to-do): a plain system
  button in the system's tint, footnote text like `Undo`, with the pop-up indicator, whose tap opens a system menu of
  days (`Sat 11/28`, `Mon 11/30`, `Pick date…`). One line, in this order: the words, `Move to`, `Undo` at the trailing
  end. From the accessibility text sizes the three go one under the other, each at the leading edge, each control at
  least 44 points high. Its time is its kind's and is not paused by the menu. VoiceOver: the words carry the custom
  actions `Undo`, then one per day (`Move to Sat, Nov 28`; after a mixed skip `Move the to-do to Sat, Nov 28` or
  `Move 2 to-dos to Sat, Nov 28`) and `Move to another day` (the menu's title, then `another day`); the elements are the words,
  `Move to`, `Undo`. The menu and its button go with the notice: dismissed, replaced, timed out or its `Undo`
  withdrawn (an open menu is dismissed with them), and a day chosen after that reports nothing. The UI test
  (`test_the_skipped_notice_takes_its_menu_with_it_when_its_time_runs_out`) pins that a menu left open goes with its
  notice when the notice's time runs out, not the explicit `dismissMenu()` call (a mutation removing that call alone still
  passed: the button's view leaves at the fade's end and takes the menu); the replaced-notice and withdrawn-`Undo` paths
  are not exercised by a touch.

The Tasks list (`TasksList`, in `native/Packages/DaythreadUI`, slice 1e.1): a plain system list with no separators,
whose rows' content is the first `UIHostingConfiguration` in the app (SwiftUI inside a list cell that holds no
editable text, `native-app.md` §4):

- **The list:** one `UICollectionView` list (`appearance: .plain`, no separators), the whole screen scrolling as one;
  nothing in it is selectable. Its first section holds one row, the control (below), and is reconfigured, never
  diffed. Then the selected list's sections: one untitled section, or in `Upcoming` one per date, its header the
  system's `UIListContentConfiguration.header()` with the date's long form (`Fri, Nov 27`), a header to VoiceOver, not
  pinned (it scrolls away with the rows, as the web's). An empty list is one row whose content is the system's
  `UIContentUnavailableConfiguration.empty()` with the list's sentence as its secondary text alone (no title, no
  image), so it is drawn quietly in the secondary colour, as the web's empty line, not as the configuration's large
  bold title (a screen-wide one would cover the control). A new reading redraws only the rows whose facts changed; a hold or an action redraws only the rows it
  changes.
- **The control:** the system's `UISegmentedControl` with the four lists, filling the row inside the list's margins at
  compact width, its own width at the leading edge at regular width. From the accessibility text sizes, where four
  titles do not fit a phone, the same row holds a plain system button titled with the selected list and the system's
  pop-up indicator, whose menu lists the four with a check by the selected one (`changesSelectionAsPrimaryAction`);
  its title starts at the list's leading margin, where the segmented control does (no leading inset of its own).
- **A Tasks row** (`TaskRowView` in a `UIHostingConfiguration`, at least 44 points tall): one line of the circle, the
  words' column, the tag and its marks, and `⋯`, as the web's phone row. The circle is a plain button with `circle` or
  `checkmark.circle.fill` (the symbol replace transition) at the body style, in the secondary colour (the tint once
  ticked); its target is one outline step wide and at least 44 points tall, the glyph centred, so the words start one
  step in. **The step** is the width of the circle symbol's image at the body style for the text size plus 8 points
  on each side, never under 44 (`TaskRowLook.step`), and a gap lies between the circle and the words at every size
  (about 12 points at the default size; at the largest sizes the glyph alone is wider than 44 points, and without the
  8 points the words began at its edge). **The outline:** below the accessibility sizes a sub-task is padded one step
  per level, so its circle stands under its parent's words; from them a level is a fixed 20 points, the day page
  editor's own indentation, since a step of the circle's width (about 78 points) left a sub-task's words a few
  letters a line. Depth is not capped at any size, and what VoiceOver reads does not change. The words'
  column: the parent line (`↳ Clean the garage`, footnote, tertiary, one line, cut at its end) above the words (body,
  wrapping, never cut), `Blocked by …` (footnote, secondary, one line, cut) under them, a kept line drawn empty at
  its height; the words have 9 points above and below. **Inks:** the words in the label colour; secondary when the
  list's row is set aside; tertiary when an action on its to-do is out; tertiary and struck through while a tick is
  held. **The tag** (footnote, secondary; the system's red when its Due date has passed), then ` · Not today` for a
  set-aside to-do in `Upcoming`: at the line's end, level with the words' first line, never cut, below the
  accessibility sizes; under the words, at their leading edge and wrapping, from them, and there under the `Blocked by`
  line when there is one, outside the words' element but read with the words, so VoiceOver's focus ring on the words
  does not enclose it (slice 1e.3b, its plan's Question 8). **The repeat mark** (slice
  1e.3a, D46) is a button: the `repeat` symbol in the tertiary colour, gone while a tick is held, its target the glyph
  plus 8 points each side and at least 44 points tall; before `⋯`, level with the words' first line, below the
  accessibility sizes, and from them after the tag on its line under the words (alone there at the words' leading edge
  when there is no tag); a tap opens the repeat editor. VoiceOver meets it after the words and the `Blocked by` line,
  before `⋯`, at every size. `⋯` is the `ellipsis` symbol in the secondary colour, a target of at least 44
  points that grows with the glyph and keeps 8 points each side of it (so the words and a tag under them stay at
  least 8 points from its ink at every size), level with the words' first line; its menu is the row's first group, then a
  section titled `Another day`, then (slice 1e.3a) an untitled section holding `Repeat…`. **VoiceOver:** three
  elements, one more for a `Blocked by` line and one more on a row that repeats: the circle (`Mark <words> done`, value
  `not done` or `done`), the words read as one element (`under <parent>, ` first when there is a parent line, then the
  words, the tag, `Not today`; from slice 1e.3b no longer `Blocked by …`) carrying the menu's items as custom actions
  in the menu's order (SwiftUI hands them over in the reverse of their declaration, so they are declared last to
  first), the `Blocked by` line as its own element after the words (a button `Blocked by Book the flights`, a pop-up
  button `Blocked by 2`, static text when it cannot open), the repeat mark (a button named for the repeat, `Repeats
  every week`), and `⋯` (`Actions for <words>`).
- **Its actions:** the list's trailing swipe (the first item with its short title, then `More`; no full swipe), the
  list's context menu on a touch and hold (the first group inline, then an `Another day` submenu, then `Repeat…`
  inline), `⋯`'s menu, the custom actions and the repeat mark all run one entry point; none is offered while the row is
  held or any action is out (`⋯` and the mark keep the system's disabled look). A tap on a SwiftUI circle does not close a swipe open on another row as a UIKit control
  would, so a tick, or an item chosen from a row, first ends any open swipe (the list leaves editing, which UIKit
  answers by closing it).

The Tasks screen (`TasksViewController`, slice 1e.1) holds that list in the Tasks tab's navigation controller, under
the large title `Tasks`, the list pulled to refresh as the day page is. Its four lists open on `Today`; a list chosen
is shown from its top. The Tasks tab tapped again while shown scrolls to the top, and tapped again at the top shows
`Today`. A tick gives the day page's light haptic and draws every row of its to-do done at once, for one second, in
place; a second tap in that second reopens it. With no copy yet the screen is `Loading tasks…` alone.

A Tasks row's actions (slice 1e.1): `⋯`'s menu, the swipe, `More`'s sheet, the context menu and VoiceOver's custom
actions all run the list's one entry point. Each action is sent and waited for, never drawn ahead: while it is out the
to-do's rows are in the tertiary colour, every row's actions on the Tasks screen are held (no swipe, `⋯` disabled, no
context menu), and the circles still tick; the day page's rows are not drawn held for it, and a choice there meanwhile is
refused in silence by the app-wide gate. The row leaves or stays with the state holding the answer, and the notice
(the day page's, held by the Tasks screen over its navigation bar) says what came of it. `Pick date…` opens the system's
calendar a row's `Pick date…` opens (nothing selected, today the first day that can be picked): a popover from the row's
trailing square on a wide screen (from the middle of the list when the row is not drawn), a sheet on the phone; a day
picked is sent once the calendar has gone, and a cancelled calendar sends nothing. A calendar or sheet made under one
account sends nothing under another.

Seen on the simulator by real touches (slice 1e.1, Task 11: `native/UITests/TasksUITests.swift` on the seeded server
3747, screenshots in `tests/evidence/native-phase-1e1/`): the four lists as the web's phone layout arranges them (the
pills as a segmented control, D1; tags as words at the line's end, D15); `⋯`'s menu with `Another day` as a titled
section; the list's context menu, the row lifted as its preview, with `Another day` as a submenu (a chevron, its items
after a tap), where `⋯`'s menu shows them inline; the swipe's two actions (`More` beside the first, in the system's grey
`.normal` style); `More`'s sheet drawn as a menu on the phone (above); the notice `On today` with `Undo` over the large
title; dark mode; and from the accessibility sizes the pop-up list button (`Today` with the up-and-down chevrons, its
menu checking the list shown) and the tag under the words. At the largest size a sub-task's words may break inside a
word with a hyphen (`Buy sun-` / `screen` at depth one), the system's hyphenation of a long word in a narrow column.

The repeat editor (slice 1e.3a, §17.5), presented by the Tasks screen for one to-do: a `UINavigationController` (no
large title) holding a `UIHostingController` with the form, presented as a popover from the row's trailing square, 320
points wide (the form 320 by 480; the form scrolls beyond); at compact width UIKit adapts it to a sheet with a medium
and a large detent, starting at medium (at large from the accessibility sizes, where the form never fits the medium
one), the grabber shown and the screen behind dimmed (D39). The Tasks screen stays in its window under it, so its
readings go on. **The form** is the system's grouped `Form`, one section in the web's order: `Repeat`, then when it
repeats `Every`, the weekday toggles (weekly from its day), `From`, `Ends`, `Ends on` (with an end), and `nextLine` as
the footer. Each value is read from the reading of the to-do the Tasks screen hands it, never kept; it is presented
filled from the reading already shown, and held when that reading is older than the state drawn. **Each change is one
`set-todo-repeat`, sent and waited for (D36)**, built from the rule the form shows (nothing predicted), naming the
to-do's own page so his words there are saved first: the changed control shows its new value while it is out, every
control is held (disabled) from the send until a reading SHOWS the answer (R1: the first reading of the to-do whose
state is at or past the answer's, applied or found unchanged; at once when one already was), and a refusal or failure
releases the form at once with its values unchanged. While any other action in the app is out the controls are held
the same way, and the to-do's rows behind are dimmed while his own change is out. **`Every` is committed once (D37):**
while the field is edited every other control is held and a tap on one only ends the editing; the keyboard toolbar's
`Done`, the sheet's `Done`, a swipe down or a tap outside end it, sending one change when the text is a whole number
from 1 to 999 other than the one shown, and nothing otherwise (the field shows the stored value again, no notice);
closing the sheet with the field edited sends that change once the sheet has gone. `Done`, a swipe down or a tap
outside close it. **It closes from elsewhere:** a reading in which its to-do is no longer open (ticked, cancelled
or removed elsewhere) dismisses it, animated, nothing sent or said; another account dismisses it at once, by
the Tasks screen's reset, nothing sent, and a control of it reached afterwards does nothing (it checks the account it
was made under).

The blocker picker (slice 1e.3b, §17.6), presented by the Tasks screen for one to-do through the same helper as the
repeat editor (the same popover from the row's trailing square, 320 by 480 at regular width; at compact width a sheet
with a medium and a large detent, at large from the accessibility sizes, the grabber shown), the screen staying in its
window under it. It opens at once with an empty list and no words of loading, filled when the reading of its to-do
lands; every later reading of that to-do redraws it, his ticks kept by id. At compact width the search field is not
focused when it opens. **Nothing is sent while it is up.** `Done`, a swipe down or a tap outside close it and, once
the sheet has gone, send one `link-tasks` with what he changed against the links the latest reading holds, waited for
as a Tasks action (D36); a second way out reported late finds no picker and sends nothing. It closes from elsewhere,
animated, nothing sent or said: a reading in which no to-do has its id, or another account.

The Calendar list (`CalendarList`, in `native/Packages/DaythreadUI`, slice 1e.2): ten days as one plain list, read
only; it acts on nothing.

- **The list:** one `UICollectionView` list (`appearance: .plain`, no separators: the web's days have none), the whole
  screen scrolling as one; nothing pins, and no section has a supplementary header. Its first section holds one item,
  the three controls, reconfigured alone when they change. Then a section per day, holding in order its header, its
  card, its history row and its rows, each an item. Only a header or a card highlights and selects: the list's own
  press highlight, the tap reported to the screen and the selection taken away at once, animated, so nothing stays
  selected. A new reading with the same items in the same places redraws only the items whose day changed (every
  header when today moved); otherwise one new snapshot.
- **The controls:** `Earlier` (the `arrow.left` symbol before its word), `Later` (`arrow.right` after), `Today`, in the
  web's order: SwiftUI's bordered buttons at their default shape and size in a `UIHostingConfiguration`, tinted the
  secondary label colour (the web's quiet pills), at the list's leading margin, 4 points apart and 8 before `Today`.
  In the row `Today` keeps its place while the first day shown is today, with no ink, no touch and nothing for
  VoiceOver, so `Earlier` and `Later` never move. In a row while the three fit the width; from the accessibility text
  sizes, where they do not fit a phone, one under another at the leading edge (`ViewThatFits`), where a hidden `Today`
  takes no room (nothing above it moves). The buttons are the bordered style's own height, about 33 points at the
  default size, under the 44-point guidance (D26: the default shape and size).
- **A day's header:** the system's `UIListContentConfiguration.header()` in a list cell (an item, not a supplementary
  header, so it takes the list's press highlight), its text attributed: the month and day in the label colour at the
  header's own font (semibold), ` · Today` in the tint or ` · Tomorrow` / ` · Yesterday` in the secondary colour, both
  semibold, then the weekday in full (` · Saturday`) in the secondary colour at the body's regular weight, as the
  web's. A later day with no page is drawn wholly in the
  secondary colour. No chevron. Wraps, never cut. VoiceOver: one element, a heading and a button, `Dec 5, Today,
  Saturday`.
- **A day's card** (when its page has written lines): the system's `UIListContentConfiguration.subtitleCell()`, the
  card's title (`Today`, `Mon`) in body semibold, the page's first two lines (`Wrote the plan · Called Lu`) in
  subheadline in the secondary colour, both wrapping with no line limit; on the system's list cell background in the
  secondary system background colour, rounded 12 points and inset by the list's horizontal margins (the web's grey
  card, without its 1-pixel inset line); pressed, the system's highlight colour. VoiceOver: one button, `Today, Wrote
  the plan · Called Lu`.
- **A past day's history row:** the system's `UIListContentConfiguration.cell()` with `Task history not shown yet.` or
  `No page for this day · task history not shown yet.` in subheadline (the web's 15 pixels) in the secondary colour,
  wrapping; no highlight, no tap.
- **A Calendar row** (`CalendarTaskRowView` in a `UIHostingConfiguration`, at least 44 points tall), lighter than a
  Tasks row and read only: no tick, no `⋯`, no swipe, no context menu, no highlight. One line: the `square` symbol at
  the body style at the row's leading edge, then 10 points (the web's gap), then the words (body, wrapping by word and
  inside a word too long, never cut, 9 points above and below), then the tag at the line's end (footnote, one line,
  never cut; the system's red when its Due date has passed, else the secondary colour). The square and the tag stand
  level with the words' first line. **Inks:** the words in the label colour and the square in the tertiary; on a later
  day with no page the words in the secondary colour and the square in the quaternary (the web's greyed future day).
  From the accessibility text sizes the tag goes under the words, at their leading edge, and the square keeps its
  place beside the first line. **VoiceOver:** one static text element, the words then the tag (`Buy paint, Due Fri`);
  the square is not read.

The Calendar screen (`CalendarViewController`, slice 1e.2) holds that list in the Calendar tab's navigation controller,
under the large title `Calendar`, the list pulled to refresh as Tasks' is. It opens on today's ten days; its days are
worked out off the main actor, only while it is on screen and only when the workspace drawn, today, the first day or
the account changed. Until the first days of the account shown are worked out the screen shows the title alone; another
account hides and empties the list at once, whichever tab is shown, by the tab bar, back to today's ten from the top. At
the account's midnight today's ten move with it, and a first day set by `Earlier` or `Later` stays, its days read again.
**A day opened (D30):** a tap on a header or a card selects the Today tab and shows that day there, by the day screen's
own change of day (his words on the day he leaves saved, its notice dismissed); there is no Back, and the Calendar tab,
tapped, is as he left it, its first day and its scroll kept. **A later day with no page (D29, D32):** its header asks
first, in the system's alert (`… hasn't happened yet`, `Cancel`, `Create page`); `Create page` opens the day on the
Today tab and makes the page there, by the day screen's own `Create page`, which decides from the day's content at that
moment (a page made meanwhile is only opened). **The tab tapped again (D31):** while shown, to the top with the large
title expanded; at that top, back to today's ten.

**Seen on the simulator (1e.2, Task 9)**, by real touches against a seeded server of its own (`native/UITests/
CalendarUITests.swift`, port 3748; screenshots in `tests/evidence/native-phase-1e2/`): the ten days light and dark,
`Earlier`, `Later` and `Today`, a header and a card opening their day, the prompt with `Cancel` and `Create page` and
the page made, the day screen's later day with `Planned or due this day` and its events row, the tab tapped again (the
navigation bar 112 points tall expanded, collapsed by the scroll, and 112 again at the top, at
`accessibilityMedium`, where ten quiet days are taller than the screen), and the largest text size. Drawn as designed:
the header's date semibold in the label colour, ` · Today` in the tint, ` · Tomorrow` and ` · Yesterday` semibold in
the secondary colour, the weekday regular in the secondary colour; a later day with no page wholly secondary, its rows'
words secondary and squares fainter. At `accessibilityExtraExtraExtraLarge` the controls stand in a column at the
leading edge (with `Today` hidden it takes no room), a header wraps after its relative word with the weekday's ` · `
starting the next line, a card's preview wraps whole, and a row's tag goes under its words, the square level with the
first line; nothing is cut. iOS 26 dims the tint of the screen under the alert (` · Today` reads grey there), the
system's own.

## Not decided yet

Phase 1 must settle:

- Row spacing on a page.
- How page references are drawn.
- Which of the web's five places has no tab on the phone. A phone's tab bar holds five items, the search tab
  included, and a sixth puts Tags and Search behind the system's More tab (seen on the simulator, 2026-11-26). Until
  Brian chooses, Tags has no tab (`docs/design/native-phase-1.md` section 6).
