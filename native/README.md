# Daythread for iPhone, iPad and Mac

A native app on Apple's frameworks only (UIKit, SwiftUI for the sign-in form, SwiftData, the Keychain). No
third-party packages, no web view.

- `Daythread.xcodeproj`: the app (`Daythread`; iPhone, iPad, Mac Catalyst; iOS 26), its unit tests hosted in the app
  (`Tests/`) and its UI tests (`UITests/`). The `App/`, `Tests/` and `UITests/` folders are synchronised groups: a file
  added there is in the target without a project edit.
- `Packages/`: `DaythreadCore` (records, lossless JSON), `DaythreadSync` (server client, Keychain, store on the device,
  `SyncEngine`), `DaythreadEditor` (a page's rows; a line's words are typed into, one row at a time, a to-do's
  circle ticks, and a to-do row draws its marks and reports its actions: the swipe, the circle's menu, ⌘/),
  `DaythreadUI` (the screens and `AppModel`; a row action is run there, with its notice and Undo). Each package's own tests run with `swift test` in its
  folder.

## Build

```sh
xcodebuild build -project native/Daythread.xcodeproj -scheme Daythread \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath native/DerivedData
xcodebuild build -project native/Daythread.xcodeproj -scheme Daythread \
  -destination 'platform=macOS,variant=Mac Catalyst' -derivedDataPath native/DerivedData
```

No development team is set; simulator builds need none and the Mac build is signed to run locally. Under that
ad-hoc signature the Mac build cannot use the Keychain (`errSecMissingEntitlement`, -34018), so it cannot keep a
session yet; that waits for a team.

## Run against a local server

The server is the build setting `DAYTHREAD_SERVER_URL`, written into `Info.plist` as `DaythreadServerURL`: Debug
`http://127.0.0.1:3000` (`npm run dev`, sign-in off), Release `https://daythread.dogrod.com`. In a Debug build only, a
launch argument overrides it and another picks the store file; a Release build always uses the `Info.plist` value.
The app that hosts the unit tests uses `http://127.0.0.1:9` unless given the argument, so a test run never reaches a
server on 3000:

```sh
xcrun simctl launch <simulator> app.daythread.Daythread \
  -DaythreadServerURL http://127.0.0.1:3741 -DaythreadStoreName scratch
```

To run your own server on another port, start it the way `scripts/ui-test.sh` does: `DAYTHREAD_STORAGE=sqlite`,
`DAYTHREAD_SQLITE_PATH` and `DAYTHREAD_LOCAL_DATA_PATH` in a throwaway directory, `vite --port <port>`.

## Tests

```sh
native/scripts/ui-test.sh                                                       # unit and UI tests
native/scripts/ui-test.sh --part a                                              # the UI tests' first part (watchdog 50 minutes)
native/scripts/ui-test.sh --part b                                              # the UI tests' second part (watchdog 50 minutes)
native/scripts/ui-test.sh --list-parts                                          # the two lists of classes, after the check
native/scripts/ui-test.sh -only-testing:DaythreadUITests                        # extra arguments go to xcodebuild
native/scripts/ui-test.sh -only-testing:DaythreadUITests/TickUITests/test_a_tap_ticks_and_a_second_tap_unticks
native/scripts/ui-test.sh -only-testing:DaythreadUITests/DraftUITests           # the day draft's UI tests only
native/scripts/ui-test.sh -only-testing:DaythreadUITests/CalendarUITests        # the Calendar's UI tests only
native/scripts/ui-test.sh -only-testing:DaythreadUITests/RepeatBlockerUITests   # the repeat editor's and the blocker picker's
native/scripts/ui-test.sh -only-testing:DaythreadUITests/LinesSeedUITests      # the lines seed (3750), read on screen
native/scripts/ui-test.sh --serve                                               # the seeded servers only, until Ctrl-C
```

The wrapper starts nine throwaway servers from this checkout, each on SQLite in a directory under the system temp
directory: 3741 with sign-in off, seeded with today's page and its to-dos, 3742 with sign-in on, 3743 with sign-in
off, seeded for the strip above the page, 3744 with sign-in off, seeded for the day draft, 3747 with sign-in off,
seeded for the Tasks tab, 3748 with sign-in off, seeded for the Calendar, 3749 with sign-in off, seeded for the
repeat editor (the five below), and 3750 with sign-in off, seeded for moving lines (today's page with headings, notes
nested to depth 2 and two chips, so two events rows; read back by the script, and `LinesSeedUITests` reads it on screen), and 3751 with sign-in off, seeded for date chips (today's page with a chip in a
to-do's row and in notes: tomorrow with a time, yesterday with none, today's, a year and more on, one in a line that
wraps; read back by the script, and only read by the tests that tap a pill); and two
proxies, 3745 in front of 3744 and 3746 in front of 3743. No server can reach a model: the wrapper removes every variable
the server's model reads (`OPENROUTER_API_KEY`, `OPENROUTER_MODEL`, `OPENROUTER_BASE_URL`) from each server's
environment, whatever the calling shell exports, so an ask for a day draft is answered without one. Today's page on 3741 holds an empty ready draft written by hand, so the app asks for none and draws no draft
line there. "Water the
plants" is only read by the tests; each test that ticks has a to-do of its own ("Tick me offline", "Tick me twice";
"Tick me" is left for looking by hand), since the seed is shared by every test and never reset. For the to-do row
(slice 1c) it adds, planned on today's page, rows with each kind of mark ("Pay the rent" due tomorrow, "File the
return" due three days ago, "Book the venue" with a Start and a Due date, "Water the fern" repeating weekly, "Paint
the fence" blocked by "Buy paint", "Return the parcel" cancelled, "Renew the passport" carried from eight days ago by
today's draft, so it reads `Since`) and one to-do for each test that acts on a row ("Move me", "Set me aside",
"Cancel me", "Undo me", "Pick a day for me", and "Show the notice", added first so its row is on the screen with the
page at its top). The row tests (`UITests/RowUITests.swift`) keep their screenshots as
attachments in the test results (`-resultBundlePath`, then `xcrun xcresulttool export attachments`); the ones in
`tests/evidence/native-phase-1c/` came from there.

The strip above the page (slice 1d.1, `UITests/MorningUITests.swift`) has a server of its own, 3743, so the rows the
tests of 3741 reach do not move down by the strip's height. Its seed, a second script run from the repository root
(it imports the web's `pageContentKey` to save a page), uses the server's own commands and saves: today's page with
two events under its template's `Events` heading and sixteen lines of notes (so the heading can reach the top of the
screen), yesterday's page with an all-day event of today's; and for the events rows (slice 1d.3a) three more events
of today's, each after 10:30, so the events line reads `Lunch with Kathy · 10:30 AM Standup with Lu`, `+4 more`:
"Pick up the kids" at 16:00 at the end of today's `Notes`, "Flight to Lisbon" at 17:30 on a document page "Trip notes"
(a row with no tap), and a chip at 19:00 in the row of the to-do "Book the table", planned today. These three, with
`Lunch with Kathy` (on yesterday's page, dated today), are the four events rows under today's `Events` heading;
`Standup with Lu` and `Dentist`, whose chips are in that section, are his own lines there and no rows. The day after tomorrow has a page with its `Events` heading
taken out and an all-day event of its own, "Call the plumber", whose chip is at the end of today's `Notes`: its row is
led by the `Events` label (reached through the calendar, as `Next day` is off on today). The events rows' tests reach
the rows through the events line, which lands on them, and read a cell's button and header traits from UI
automation's snapshot (`traits`, which it does not document: a test fails if it is gone). On yesterday's page "Pay the gas bill" due today, "Start the essay" started today and
"Call the insurance company about the claim from last spring" due today (its tag goes under its words); on today's
page "Return the library books", due the day before yesterday, which is yesterday's `Due soon`; and three to-dos set
aside, one for each test that acts ("Fix the bike", "Bring me back later", "Plan me for later": `Not today · 3`). A
test that acts sets its to-do aside again when it ends, through the server's commands, so every test meets
`Not today · 3`; `test_twenty_due_soon_rows` adds seventeen to-dos due today, on a day page three days back that no other test
looks at, and cancels them when it ends. Their
screenshots are in `tests/evidence/native-phase-1d/`, and the events rows' in `tests/evidence/native-phase-1d3a/`. The landscape test is skipped when the simulator does not turn
the app. No draft is seeded on 3743: the app asks for one, the server (no model) answers a failed draft, which the app
stores, and the draft's line reads `Couldn’t draft · Retry` above the strip
(`test_a_failed_draft_says_couldnt_draft_with_retry`).

The day draft (slice 1d.2a, `UITests/DraftUITests.swift`) has a server of its own, 3744. Its seed, a third script run
from the repository root, uses the server's own commands and a save: day pages eight, four and three days back and
today; "Call the dentist", "Book the flights" and "Water the ferns" made and planned eight days back (so each
suggestion's age is that day's, `Fri 11/20`, and an applied one reads `Since`); "Water the ferns" in a hand-written
draft of four and of three days back, each skipped (`skipped Tue, Wed`); the template's line under `Notes` given the
words "Read a chapter", for the test that puts the caret there; and today's draft, a hand-written `set-draft` (ready,
recipe 5) of five items: `i1` "Book the flights" filling the template's empty to-do, `i2` "Call the dentist" after it,
`i3` "Water the ferns" with no anchor, `i4` a new to-do "Renew the passport" and `i5` a bullet "Pack the charger" after
the empty to-do; and "Fix the bike", made eight days back and planned on no day, in the draft's `moreOpen`. The web's
placing puts `i3` right after `TODO` (an empty row is not a to-do of the run under the heading), `i1` in the empty
to-do's place (slice 1d.2b) and the three others after it, in that order: `5 suggestions`, then the fold `1 more open`
(`Fix the bike` under it). `Water the ferns`, skipped on two earlier days, ends its small text in `Another day` (slice
1d.3b), and a skip of `Call the dentist` (`i2`) or `Book the flights` (`i1`) offers `Move to` in its notice: the tests of
moving tap both by a real touch. Each test that acts either ends with its `Undo` or has the server put the draft back
when it ends (first a move left in it, an item with `until`, undone by the server's `undo` of its `by` while the
workspace's one undo slot still holds it, then waited for until its to-do is planned eight days back again: no other
command clears an `until`, and `reopen-draft` passes over such an item; then the server's `undo` of the operation that
applied an item, named on the item as `by`; `reopen-draft` for a skip; the server's `undo` of `plus`'s plan of `Fix the
bike`), so every test meets `5 suggestions` and `1 more open`. One `Move to` moves several items under one
operation; the restore undoes each operation once. A move whose undo the slot no longer holds cannot be taken back by
any command: it fails the test that left it and stays on the server, and since the run is one `xcodebuild` over a server
seeded once, every later `DraftUITests` test of that run would meet the changed draft, so each fails at once in its
setup, naming the test that left the move, instead of running. Run `native/scripts/ui-test.sh` again: it seeds afresh. The
tests of the hold (`Suggestions ready · Show`) skip the five on the server before the launch, type a key every half
second in the line under `Events`, and reopen the five on the server meanwhile: the app learns of it when it loads the
workspace after the next save, whose answer does not start from its copy. Each takes its characters out again with
the Delete key at the end and waits until the server holds the line as it was, so the next test loads the page as
seeded (a test that fails halfway may leave them). The proxies are `native/scripts/ui-proxy.mjs` (its tests: `node --test native/scripts/ui-proxy.test.mjs`). The one
on 3745 passes everything on to 3744 and holds each `POST /api/v1/commands` 3 seconds, so a test sees an action while
it is out (its row dimmed, the others held); the app's store for it is its own, the world the same. Both proxies answer
`GET /proxy/idle` themselves, with `idle` once no command they hold is open and none came in the last second (503
after a minute): the held test's teardown waits for it before it puts the draft back. Their screenshots are in
`tests/evidence/native-phase-1d2a/`, `tests/evidence/native-phase-1d2b/` and, for moving, `tests/evidence/native-phase-1d3b/`. `Preparing…` is not seen on the simulator: a server with no model answers at
once; the app's unit tests hold the ask out to see it. The proxy on 3746 passes everything on to the morning's server
and counts the app's asks for a day draft (`POST /api/v1/day-draft`), answering the count at
`GET /proxy/count?path=/api/v1/day-draft` (not passed on): `test_a_failed_draft_says_couldnt_draft_with_retry` runs
through it, so it sees that `Retry` asked again, once. Every other morning test talks to 3743 directly.

The Tasks tab (slice 1e.1, `UITests/TasksUITests.swift`) has a server of its own, 3747. Its seed, a fourth script run
from the repository root, uses the server's own commands and saves: day pages for yesterday, today, tomorrow and the
day after, and a document `Errands`. Today's page holds "Pack the bag" with "Buy sunscreen" nested under it (one save
of the page), "Call the bank" due today, "Take out the bins" repeating weekly, and "Set me aside" and "Move me from
today" for the tests that act on a row planned today; `Errands` holds "Fix the bike", "Plan me today", "Move me" and
"Pick a day for me" with no dates (`Unscheduled` in `Open`), "Renew the passport" starting in three days and due in
five (two rows in `Upcoming`), "Paint the fence" blocked by "Buy paint" (the link read back before the seed goes on),
and forty more ("Errand 01" to "Errand 40") so `Open` scrolls; yesterday's page "Read a chapter" and the done "Clean
the garage" with "Sort the boxes" nested and open (`↳ Clean the garage` in `Open`); "Water the ferns" (due next week)
and "Bring me back", each planned today and then set aside; tomorrow's page "Book the flights" with "Choose seats"
nested; and "Pay the rent" planned, starting and due the day after tomorrow (`Do · Due · Start`). Each test that acts
has a to-do of its own, ends with its `Undo` where it has one, and has the server put the to-do back when it ends
(`plan-task`, `not-today`, `task-status` open, or the server's `undo` of the last operation for one planned on no
day), waited for; a restore that fails stops the rest of the class, naming the test. A swipe is opened by a drag (UI
automation's `swipeLeft()` opens none), and its buttons are found inside the list beside its `More`, never by name
alone (the navigation bar's overflow button and a segment share names with them). A restore that the server
refuses, or does not hold in time, throws (`require`, `requireSoon`) and stops the class: the
rest of its tests stop in their setup, naming the first, by a page `tasks-seed-changed` the restore writes on 3747 (the
test runner restarts after a failure and forgets anything held in memory). These throwing forms and the mark live in
`UITests/Launch.swift` beside `SeededServer` (`require`, `requireSoon`, `markSeedChanged(_:page:)`,
`seedChangedMark(page:)`), shared by the Tasks and Calendar tests, each class with a mark page of its own.

The Calendar tab (slice 1e.2, `UITests/CalendarUITests.swift`) has a server of its own, 3748. Its seed, a fifth script
run from the repository root, uses the server's own commands and saves: day pages for yesterday, today and tomorrow and
a document `Errands`; "Pack the bag" planned today, "Book the flights" and "Renew the passport" planned tomorrow (the
second due yesterday: `Was due …` in red), "Pay the rent" due tomorrow and "Water the ferns" due three days on, both on
`Errands`. Today's page is then saved whole: the heading `Notes`, "Wrote the plan", "Called Lu" (its card), "Dentist"
with a chip three days on at 10:00 (the later day's events row, its place `<today> · Notes`), the heading `Plan` and
"Pack the bag"'s row as the page held it; yesterday's page holds "Read the news". Nothing on three or five days on and
no page before yesterday, so the Calendar shows a quiet later day with a row, both history sentences, and a day for
`Create page`. Its today is checked equal to 3741's. Only `test_create_page_makes_the_page` writes: its restore puts the
page it made in Trash (`delete-page`) and waits until no live page of that day is held, so a re-run against the
same server (`--serve`) makes `day:<date>:2`, which the test accepts. The later day's screen is reached by the day title's calendar, so no page is
made to see it. The tab-tapped-again test runs at `accessibilityMedium` (the app's launch argument): at the default
size ten quiet days fit the screen and nothing scrolls. The
order of VoiceOver's custom actions on a row is checked only when asked, by a hosted unit test
(`Tests/TasksVoiceOverTests.swift`) that turns the app's accessibility on as an assistive technology does (SwiftUI
builds a hosted row's elements only then) and puts back the value it read:
`TEST_RUNNER_TASKS_VOICEOVER_ORDER=1 xcodebuild test … -only-testing:DaythreadTests/TasksVoiceOverTests`. It calls a
private switch of the system, so it is off in the default suite and in CI; otherwise the order is a hand check with
VoiceOver. Its
screenshots are in `tests/evidence/native-phase-1e1/`. What the Tasks lists cost (the reading off the main actor, the
first layout of `Open`, a tick's turn) is measured in `docs/plan/native-phase-1e1.md`, "Cost, measured".

The repeat editor (slice 1e.3a, `UITests/RepeatBlockerUITests.swift`) has a server of its own, 3749, so a restore
that does not land stops only its own class (its tests change repeats, which the Tasks rows draw). Its seed, a sixth
script run from the repository root with the Calendar seed's helpers, uses the server's own commands: today's page
with "Repeat me" (no repeat) and "Stop repeating" (daily), the two the tests change; three repeating to-dos the tests
only read, for the looks: "Call mum" (monthly, due three days ago: `Was due <weekday>`, its mark after the tag),
"Water the fern" (weekly on today's and tomorrow's weekdays) and "Take vitamins" (daily, ending two weeks on); and a
document `Errands` with "Errand 01" to "Errand 40". It reads the repeats back and stops unless `Stop repeating` has
exactly its one daily record and `Repeat me` none; its today is checked equal to 3741's. Each test that writes has the
server put `Repeat me` back with no repeat and `Stop repeating` daily (`set-todo-repeat` of `null`, or of the seed's
rule), read back through `todoRepeats`; a restore that fails stops the class by a page `repeats-seed-changed`. Every
change in the editor holds its form until the form shows the answer, so a test waits for the control it touches next
to be enabled. Its pickers read `<row>, <value>` (`Repeat, Weekly`), its weekday toggles are switches named for the
day, its field is `Every how many`, the number pad's `Done` is in a toolbar, and its `Ends on` is a compact date
picker whose calendar names its days as the day picker's do ("Friday, January 1", `Next Month`), so `calendarDay`
picks them; that calendar closes on a tap outside it. Its screenshots are in `tests/evidence/native-phase-1e3a/`.

The blocker picker and the `Blocked by` line (slice 1e.3b) are tested in the same class on the same server. The seed
adds, after the repeats, six to-dos on today's page ("Hang the shelf", "Order tiles", "Mount the mirror", "Fix the
door", "Sand the door", "Plan the trip"), "Measure the wall" on tomorrow's page and "Buy paint" on `Errands`, and four
links, one `link-tasks` each, in this order: "Hang the shelf" blocked by "Order tiles", then by "Measure the wall" (its
line the menu `Blocked by 2`), "Mount the mirror" by "Buy paint" (a line on a document page: words), "Sand the door" by
"Fix the door" (a line that opens; in "Fix the door"'s picker, "Sand the door" greyed with `Waits on this one`). It
reads each to-do's page and the four links in order back and stops on a mismatch. "Plan the trip", linked to nothing,
is the one the tests pick for. Each test that may change a link has the server take off every link that is not the
seed's and add any of the four that is missing (`link-tasks`), then read the four back in order; a restore that fails
stops the class by the same page. Today's page now holds more rows than the screen, so a test drags the Tasks list to a
row before it touches it. The picker's rows are cells holding the to-do's words as static text, a picked one with the
selected trait; a tap that follows the sheet's opening can be lost, so a test waits for the trait before it goes on.
Its screenshots are in `tests/evidence/native-phase-1e3b/`.

The day page's row (slice 1e.3c) is tested on the same server, its seed unchanged, by `UITests/DayRowSheetsUITests.swift`:
the repeat mark and the circle's menu opening the repeat editor over the day page, the swipe's `More` opening the
blocker picker, their notices and `Undo`, the `Blocked by` line opening a line on the same day and, from the menu of two,
on tomorrow's page, a line on `Errands` as words, and a tap on a date tag still placing the caret. The helpers both
classes use (reaching a row, the sheets' controls, putting the seed back) are in `UITests/RepeatsSeed.swift`, and a
restore that fails stops both classes (one seed, one mark). UI automation builds a list cell's elements from its views,
not from the cell's `accessibilityElements`: on a day row the marks are one static text, the repeat mark's control an
unnamed element and the line's an unnamed button, so a test touches the repeat glyph at the marks label's leading edge,
finds the line by its unnamed button in the row's cell, and asserts which row it touched by what opens. VoiceOver's
elements themselves (order, labels, traits, frames) are read by the editor's on-request `RowVoiceOverTests`
(`TEST_RUNNER_DAY_ROW_VOICEOVER_ORDER=1`). Its screenshots are in `tests/evidence/native-phase-1e3c/`.

**Not between midnight and 01:00.** In that hour the simulator and macOS read the workspace's zone,
America/Vancouver, as UTC−7 (`MST`, permanent) while the seeding server's Node reads it as UTC−8 (`PST`), so a seed's
today is a day behind the app's and the seeded UI tests fail at their first step. Run them after 01:00 local until
the two time zone databases agree.

What the day draft costs (a keystroke, a state drawn, the first state of a run) is measured in
`docs/plan/native-phase-1d2a.md` and `docs/plan/native-phase-1d2b.md`, "Cost, measured".

The wrapper passes the
addresses and the seeded day to the UI tests (`TEST_RUNNER_DAYTHREAD_SERVER_URL`,
`TEST_RUNNER_DAYTHREAD_SIGN_IN_SERVER_URL`, `TEST_RUNNER_DAYTHREAD_MORNING_SERVER_URL`,
`TEST_RUNNER_DAYTHREAD_DRAFT_SERVER_URL`, `TEST_RUNNER_DAYTHREAD_SLOW_DRAFT_SERVER_URL`,
`TEST_RUNNER_DAYTHREAD_COUNTED_MORNING_SERVER_URL`, `TEST_RUNNER_DAYTHREAD_TASKS_SERVER_URL`,
`TEST_RUNNER_DAYTHREAD_CALENDAR_SERVER_URL`, `TEST_RUNNER_DAYTHREAD_REPEATS_SERVER_URL`,
`TEST_RUNNER_DAYTHREAD_TODAY`),
runs `xcodebuild test`, and on exit stops the servers, removes their directories and removes the stores the tests made in
the app's container. Run any other way, the UI tests skip. The app hosting the unit tests is pointed at `127.0.0.1:9`,
where nothing listens. A run with no `--part` takes about 71 minutes (bound it by a watchdog of 90 minutes). The UI
classes are split in two named parts, `--part a` and `--part b`, each starting every server and seed and running only its
classes (the lists are `part_a` and `part_b` at the top of the script; each part takes about 30 minutes, bound it by a
watchdog of 50 minutes: measured in slice 1f.3a, `a` 29.0 minutes and `b` 30.1; in slice 1f.2, with `SlashUITests` in
`a`, `a` 29.1 and `b` 26.3, with the build and the seeds; in slice 1f.3b, with `ChipsUITests`' two date tests in `b`:
`a` 29.5 and `b` 32.3; in slice 1f.4, with `BarUITests` at the end of `a`: `a` TO FILL and `b` TO FILL
). "The whole run" is three runs, each with its own watchdog: the app's unit tests (`-only-testing:DaythreadTests`, 30
minutes; measured 12.8, 13.9 in slice 1f.2 and 13.4 in slice 1f.3b), `--part a` and `--part b`. The looks of a class run only on request,
each by its own variable (`TEST_RUNNER_DAYTHREAD_LINES_LOOKS`, `TEST_RUNNER_DAYTHREAD_CHIPS_LOOKS`,
`TEST_RUNNER_DAYTHREAD_SLASH_LOOKS`, `TEST_RUNNER_DAYTHREAD_DATE_LIST_LOOKS`, `TEST_RUNNER_DAYTHREAD_BAR_LOOKS` set to `1` in the environment of
`ui-test.sh`); `SlashUITests/testTheSlashListLooks` alone takes about 9 minutes with the build, and
`ChipsUITests/testTheDateListLooks` about 10 (measured in slice 1f.3b: 589 s), and `BarUITests/testTheBarLooks`
about 6 (measured in slice 1f.4: 278 s for the test, the build already made; 5.4 minutes with the run's start). Before anything starts (`--serve` and
a run with no part included) the script checks that every `XCTestCase` subclass under `native/UITests` is in exactly
one part and exits 1, naming the class, when one is in neither or both, so a new class cannot be left out of the whole
run.
`-only-testing:` runs one class or one test. With `--part a` (or `b`) an `-only-testing:` argument does not narrow the
part: the run takes the part's classes AND the named ones, so it widens the run.

The UI tests read the server the way any client does (`GET /api/v1/workspace` on 3741, where sign-in is off). Offline
is a launch with `-DaythreadServerURL http://127.0.0.1:9` and the same `-DaythreadStoreName` as the launch before it.
A test picks a day in the system calendar only through `calendarDay(_:adding:in:)` (`UITests/Launch.swift`): it matches
the day button's whole label ("Friday, January 1", no year even in the next year) and turns the month forward to it.
The landscape row test (`RowUITests`) is skipped when the simulator does not turn the app; the editor's unit test
`plan_for_today_ends_at_the_rows_trailing_margin` holds the same margin.

The writing tests (`UITests/WritingUITests.swift`) type into today's page and read the page back from the server:
each types words of its own, at the end of the page under Notes or in the template's empty to-do, since the seed is
shared and never reset. They are written for one run per seeded server, as the wrapper starts one: run again against
the same server (one kept by `--serve`), they meet the words and to-dos the run before left. The one that changes the page "on another device" saves it through `POST /api/v1/saves`
with the page's revision and content key read first (`SeededServer.save` in `UITests/Launch.swift`, which holds its
own copy of the web's `textKey`). The simulator keeps the keyboard last used: the tests turn it to English with the
globe key before typing, and the Chinese test turns it to Pinyin and taps the keys one by one (`typeText` would put
the letters in past the input method), then back. They need the simulator's keyboard list to hold
`zh_Hans-Pinyin@sw=Pinyin` after English (Settings, General, Keyboard, Keyboards); the test changes nothing there.

## How typing feels

`Tests/TypingFeelTests.swift` times a keystroke to the list laid out again, 50 characters into the 150th line of a
page of 300 lines and, for comparison, the 5th of 10, five runs each, with the engine and a store on disk real and a
server that never answers. It prints each run and the median (search the output for `TypingFeel:`). It only measures
unless asked to hold the budget, one and a half times the medians measured on the machine that set it (written in
the test):

```sh
TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1 xcodebuild test -project native/Daythread.xcodeproj -scheme Daythread \
  -only-testing:DaythreadTests/TypingFeelTests \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath native/DerivedData
```

The two typing tests type with the strip above the page on screen (100 to-dos set aside, 100 due, 200 date chips on the
past pages) and with today's draft on it (four suggestions drawn as guest rows above the typed line, and a stored draft
of 20 decided items on each of the 365 days before today); `TEST_RUNNER_DAYTHREAD_FEEL_DRAFT` takes three variants.
`placed` (the default) types with today's draft on the page from the first state: one of the four suggestions a fill in
place of an empty to-do slot two lines above the typed line (the slot is in the editor's `hiddenLines`), and `3 more
open`, folded. `held` brings the same draft by a state after the first keystroke, so the typing runs with the
suggestions held (`suggestionsHeld`; the hold's wait never returns). `off` has no draft in the workspace, to read the
draft's cost from the difference. Every variant has the same page, the empty slot included.
`TEST_RUNNER_DAYTHREAD_FEEL_EVENTS` takes `few` (the default: two chips dated today, so the events label and two rows
above the typed line) or `twenty` (twenty chips dated today, ten on past day pages and ten on document pages: twenty
rows under the label), to read what the events rows add to a keystroke and to a state drawn; the screen asserts the
rows, above the typed line, before the typing and after it.
`TEST_RUNNER_DAYTHREAD_FEEL_MOVES` takes `none` (the default: the fixture as it was) or `four` (the four placed
suggestions are carried to-dos, each skipped in the drafts of the two days before today, so each ends in the menu
button `Another day`; each of the two latest stored drafts holds four more skipped items), to read what the button adds to a
keystroke and to a state drawn; the screen asserts, before the typing and after it, that the guests with a menu are the
suggestions the draft says were skipped, and that `four` has all four (all four in view on the 300-line page, two on
the 10-line page, where the strip and events rows push the others off the screen). An unknown value of any of the three variables
fails the test. The typed page's to-dos are the last of the workspace's
list, as a real workspace gives them no place at the front; a keystroke finds each row's
to-do through the `TodoIndex` (`task(_:)`), not by a search of the list from its first. The runs print beside each
median the time to the engine's state drawn, which is not budgeted: that is where the strip's facts show, since the day
screen reads them for each state it draws. `test_the_draft_view_on_a_large_workspace` and
`test_what_the_draft_adds_to_a_state` print the draft's index and view and what it adds to a state. A fourth test,
`test_the_strips_facts_on_a_large_workspace`, prints the time to build the index of 3,000 to-dos and the time of today's
facts read from it. Two tests measure the Tasks screen on the draft view's workspace with a Tasks fixture added (150
to-dos planned on the 30 days after today, 300 starting over the next 60, 50 to-dos nested under another and a day
template of 10 rows nested two deep; the test asserts and prints `Open`'s rows and `Upcoming`'s dates first):
`test_the_tasks_reading_on_a_large_workspace` prints, off the main thread, the index with ancestry built whole and
reusing the one before, `Open` and `Upcoming` read from it, and their sums for a state, then the same on a variant
whose due dates are spread over `Upcoming`'s 60 days (the fixture itself puts 2,910 rows on tomorrow);
`test_the_tasks_list_on_a_large_workspace` prints, on the main thread, the first `apply` of each list into a `TasksList`
with its layout; for a state with one due date changed, the key compare of two equal workspaces, the `apply` and the
layout, and their sum; and for a to-do set aside, the `apply` and the layout. It asserts which path each change takes
(`snapshotsApplied`): in `Open` the due date's change is in place and the set-aside to-do leaves the list; in `Upcoming`
the due date's change moves the to-do to another date and the set-aside row changes in place. Neither is budgeted; the bars are in `docs/plan/native-phase-1e1.md` ("Cost, measured"). Two more
measure the Calendar on the same workspace, its ten days shown from the fixture's today, and on the spread variant
(each asserts and prints the rows of each day and the days with a card first: tomorrow holds 2,910 rows on the
fixture, 54 spread): `test_the_calendar_reading_on_a_large_workspace` prints, off the main thread, the index with
ancestry built whole and reusing the one before, the ten days (`CalendarDays.of`) read from it, and their sum for a
state; `test_the_calendar_list_on_a_large_workspace` prints, on the main thread, the first `apply` of the ten days into
a `CalendarList` with its layout; for one to-do planned on tomorrow's page given a Due date after the ten days (its tag
changes, it stays listed), the `apply`, the layout and their sum; and for a to-do due tomorrow ticked (it leaves), the
`apply` and the layout. It asserts which path each change takes (`snapshotsApplied`: none for the tag, one for the
tick) and that the retagged row alone is redrawn. Neither is budgeted; the bars are in `docs/plan/native-phase-1e2.md`
("Cost, measured"). Both also run with the default suite, where they assert those counts and paths and never a time;
the times they print are only worth quoting from a run with the machine quiet. To run the two alone:

```sh
xcodebuild test -project native/Daythread.xcodeproj -scheme Daythread \
  -only-testing:DaythreadTests/TypingFeelTests/test_the_calendar_reading_on_a_large_workspace \
  -only-testing:DaythreadTests/TypingFeelTests/test_the_calendar_list_on_a_large_workspace \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -derivedDataPath native/DerivedData
```

A median is the middle of five runs; read the runs beside it, since a run that overlaps other work
on the machine (another build, a simulator in use) reads high. The measurement must be run alone: check `pgrep -fl
xcodebuild` first, and discard and repeat a run that overlapped another. The medians measured are written at the end of
`docs/plan/native-phase-1d.md` and `docs/plan/native-phase-1d2a.md` ("Cost, measured"); in short, on an M4 Mac: the
index of 3,000 to-dos on 300 pages about 55 ms a state (on the typing path the rows already read it; where the list
takes the page, another page is opened or the day has no page, the strip's facts build one of their own), today's facts
from it about 3.4 ms, the strip about 14 ms a state on the 300-line page in all, and a keystroke 9.3 ms (300 lines) and
3.3 ms (10 lines) against limits of 10.56 and 4.01, unchanged by the strip. The day draft (suggestions on the page, a
year of stored drafts) costs no keystroke (9.6 and 3.4 ms, the same as without it), about 20 to 30 ms a state drawn (the
draft view about 14 to 17 ms, the index reusing the one before it about 6 ms more), and about 120 ms more on the first
state of a run, when the index reads the year of drafts whole (about 170 ms against 50). A wait for the engine's state
that fails says what the model held when it gave up and, after a further two minutes, whether the state came late or not
at all. A main thread held alone for 10 s or more is named by where it was, whether the wait saw it (while waiting for
the state) or a keystroke's own call took that long (inside `insertText`, or the list's layout): it fails the test only
with the budget enforced, and otherwise prints a line beginning `TypingFeel: main thread held`. A main thread that does
not answer for 5 s has its stack printed once per test, under `TypingFeel: main thread stack while held`.
Read again in 1e.3a (Task 9, inside a whole run of the app's unit suite, not alone, the load average 12.6 falling to
5.6): a keystroke 8.09 ms (300 lines) and 3.58 ms (10 lines), the Tasks reading's state (the index reusing plus `Open`)
about 113 ms, as in `docs/plan/native-phase-1e3a.md` ("Cost, measured").

Leave it off in CI and on other machines: their times differ, and a budget from this Mac would only be noise there.

`--serve` seeds the same nine servers (and the proxies) and keeps them until Ctrl-C, for looking at the app by hand: launch it with
`xcrun simctl launch <simulator> app.daythread.Daythread -DaythreadServerURL http://127.0.0.1:3741
-DaythreadStoreName test-<anything>` (3743 for the strip above the page, 3744 for the day draft, 3747 for the Tasks tab, 3748 for the Calendar, 3749 for the repeat editor and the blocker picker, 3750 for moving lines, 3751 for date chips; a `test-` store is removed when the wrapper
stops). Screenshots:
`xcrun simctl io <simulator> screenshot <file>.png`.

The UI tests are not run in CI: they need the simulator and the local servers. Run them before merging a change to
the app's screens.

Rules for a shared machine:

- Port 3000 and `.daythread-local/` belong to the server you use day to day: tests never start anything on 3000,
  never point the app at it, and never read that directory.
- One simulator: `iPhone 17`, iOS 26.5, named in the wrapper (`DAYTHREAD_SIMULATOR_NAME` and
  `DAYTHREAD_SIMULATOR_OS` override it). Leave the other simulators alone; put its appearance and text size back if you
  change them.
- Build output goes to `native/DerivedData` (ignored).

## On the device

The server's origin (scheme, host and port) is part of who you are signed in to: the store and the session are named
after it, so a build pointed at one server and later at another keeps two copies and two sessions, and never sends one
server's token to the other. The origin's slug is the origin lower-cased with every character outside `[a-z0-9.-]`
replaced by `-` (`https://daythread.dogrod.com` is `https---daythread.dogrod.com`).

- The store: `Application Support/Daythread/workspace-<slug>.store` (in a Debug build, `<name>.store` with
  `-DaythreadStoreName`), left out of backups, and on iPhone and iPad readable once the device has been unlocked after
  a restart. In the simulator: `xcrun simctl get_app_container <simulator> app.daythread.Daythread data`, then
  `Library/Application Support/Daythread`.
- The session: one Keychain item, service `app.daythread.Daythread.<slug>`, readable once the device has been unlocked
  after a restart, and on this device only (no backup, no migration).

## When a load fails

With nothing on the device to show, a failed load shows "Couldn't load" and a "Retry" button; with a copy shown, the
prompt reads "Offline · showing what was last loaded" or, for any other failure, "Couldn't update · showing what was
last loaded". The app refreshes whenever it becomes active. The sync engine logs each pass, each failure (its case and
status), each outbox outcome (operation id and outcome) and each sign-in and sign-out under subsystem
`app.daythread.Daythread`, category `sync`, never a token, a title or a document's text; a workspace that does not
read is logged with the row and field that failed:

```sh
xcrun simctl spawn <simulator> log show --last 1h --info \
  --predicate 'subsystem == "app.daythread.Daythread" AND category == "sync"'
```

## The audit

Debug builds check, for each new revision of the workspace, that every page's document writes back byte for byte,
and log the result under subsystem `app.daythread.Daythread`, category `audit`:

```sh
xcrun simctl spawn <simulator> log show --last 1h --info \
  --predicate 'subsystem == "app.daythread.Daythread" AND category == "audit"'
```

When any page fails, the More menu (`ellipsis`, the navigation bar's last item) gains a first row, "Round trip · N
of M pages fail".

The More menu offers "Sign out" only while a session is stored (never against a server with sign-in off); with
nothing to put in it, the More button is not shown.
