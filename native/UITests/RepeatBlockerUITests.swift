import Synchronization
import XCTest

/// `Repeat…` from a Tasks row (`native-phase-1.md` §17.4 and §17.5, slice 1e.3a) by real touches, on its own seeded
/// server (`native/scripts/ui-test.sh`, port 3749): the row's menu and its repeat mark opening the repeat editor, each of
/// the editor's controls, the answer in the Tasks notice and its `Undo`, and the editor as it looks. Every change is sent
/// and the form held until it shows the answer, so a test waits for the control it touches next to be enabled. Each test
/// that writes has the server put `Repeat me` (no repeat) and `Stop repeating` (daily) back when it ends, by the server's
/// own `set-todo-repeat`, waited for; a restore that does not land stops the class. Today is the server's, read from the
/// wrapper.
///
/// And `Blocked by…` (slice 1e.3b, §17.4, §17.6 and §17.7): the blocker picker opened from a row's `⋯`, its search, a
/// pick, `Done`, the notice and `Undo`; a loop greyed with its reason; the row's `Blocked by` line opening a blocker's
/// line on the Today tab, for one blocker and from the menu of two; a line on a document page as words; and how it all
/// looks. A test that may change a link has the server put the seed's four links back (`link-tasks`) when it ends.
final class RepeatBlockerUITests: XCTestCase {
  /// The first test whose restore could not put the seed back, and why: every later test of the class stops in
  /// `setUp`, naming it. Set once. Also written to the seeded server (`SeededServer.markSeedChanged`): the test runner
  /// is restarted after a failure in an async test, which forgets this.
  private static let seedChangedBy = Mutex<String?>(nil)

  override func setUp() async throws {
    continueAfterFailure = false
    if let first = Self.seedChangedBy.withLock({ $0 }) { throw SeedChanged(first: first) }
    if let first = try await repeatsServer().seedChangedMark(page: "repeats-seed-changed") {
      throw SeedChanged(first: first)
    }
  }

  // MARK: Repeat…

  /// `⋯`, `Repeat…`, `Weekly`: the form grows its rows, `Done` closes it, the notice says the server's words with
  /// `Undo`, and the row draws its mark; `Undo` takes the repeat off again, on the server too.
  @MainActor
  func test_repeat_from_the_menu_then_undo() async throws {
    let server = try repeatsServer()
    putTheSeedBackWhenDone()
    let app = try openTasks()
    try choose("Repeat…", fromTheMenuOf: "Repeat me", in: app)
    let bar = app.navigationBars["Repeat"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10), "the editor's title")
    XCTAssertTrue(bar.staticTexts["Repeat me"].exists, "its subtitle, the to-do's words")
    XCTAssertEqual(picker("Repeat", in: app).label, "Repeat, Off", "off at first")

    try pick("Weekly", from: "Repeat", in: app)
    // From here to `Undo` nothing waits but for what it reads: the notice lives 8 seconds from the answer, and each
    // wait of UI automation's costs about a second. It is said under the sheet while the sheet is up, its `Undo`
    // reachable once the sheet goes (D36): `Done`, then `Undo` at once. The mark's words after a change are read in
    // `test_the_editor_as_it_looks`, outside any notice's time.
    let rows = ["Every", "On these days", "From", "Ends"].map {
      app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", $0)).firstMatch
    }
    XCTAssertTrue(rows[1].waitForExistence(timeout: 10), "the weekdays' row")
    XCTAssertEqual(rows.map(\.exists), [true, true, true, true], "the rows Every, On these days, From, Ends")
    XCTAssertTrue(app.showsNotice("Repeats every week", timeout: 5), "the notice, under the sheet")
    bar.buttons["Done"].tap()
    tapUndo(in: app)
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30))
    XCTAssertTrue(mark(of: "Repeat me", in: app).waitForNonExistence(timeout: 10), "the mark gone")
    try await server.requireSoon("no repeat on Repeat me", timeout: 30) {
      try await server.repeatRecords(of: "Repeat me").isEmpty
    }
    app.terminate()
  }

  /// The mark (a button named for the repeat) opens the editor on `Daily`; `Off` turns it off: `Repeat off`, no mark.
  @MainActor
  func test_the_mark_opens_the_editor_and_off_stops_it() async throws {
    let server = try repeatsServer()
    putTheSeedBackWhenDone()
    let app = try openTasks()
    let stopMark = mark(of: "Stop repeating", in: app)
    XCTAssertTrue(stopMark.waitForExistence(timeout: 10), "the mark")
    XCTAssertEqual(stopMark.label, "Repeats every day")
    stopMark.tap()
    XCTAssertTrue(app.navigationBars["Repeat"].waitForExistence(timeout: 10), "the editor")
    XCTAssertEqual(picker("Repeat", in: app).label, "Repeat, Daily")

    try pick("Off", from: "Repeat", in: app)
    XCTAssertTrue(waitUntilEnabled(picker("Repeat", in: app)), "the form shows the answer")
    XCTAssertEqual(picker("Repeat", in: app).label, "Repeat, Off")
    XCTAssertFalse(picker("Ends", in: app).exists, "one row left")
    // Under the sheet while it is up (D36): read before `Done`, within the notice's 8 seconds.
    XCTAssertTrue(app.showsNotice("Repeat off", timeout: 5), "the notice")
    closeEditor(in: app)
    XCTAssertTrue(mark(of: "Stop repeating", in: app).waitForNonExistence(timeout: 10), "no mark")
    try await server.requireSoon("no repeat on Stop repeating") {
      try await server.repeatRecords(of: "Stop repeating").isEmpty
    }
    app.terminate()
  }

  /// `Every` typed and committed once, by the number pad's keyboard toolbar `Done` (D50).
  @MainActor
  func test_every_typed_and_committed_by_the_toolbars_done() async throws {
    let today = try Wrapper.today()
    let server = try repeatsServer()
    putTheSeedBackWhenDone()
    let app = try openEditor(fromTheMarkOf: "Stop repeating")
    let field = app.textFields["Every how many"]
    XCTAssertTrue(waitUntilEnabled(field), "the field")
    // At the text's end (the field is trailing-aligned), so Delete takes the stored `1`.
    field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the number pad")
    field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "3")
    XCTAssertEqual(field.value as? String, "3", "the text replaced")
    app.toolbars.buttons["Done"].tap()

    let unit = app.staticTexts["Every, days"]
    XCTAssertTrue(unit.waitForExistence(timeout: 10), "days")
    // Read while the sheet is up, under it (D36): the notice lives 8 seconds from the answer, and the waits below cost
    // UI automation about a second each.
    XCTAssertTrue(app.showsNotice("Repeats every 3 days", timeout: 5), "the notice")
    XCTAssertFalse(app.keyboards.firstMatch.exists, "the pad gone")
    XCTAssertTrue(field.waitForValue("3", timeout: 10), "the field: \(field.value ?? "none")")
    XCTAssertTrue(waitUntilEnabled(field), "the form shows the answer")
    XCTAssertTrue(
      app.staticTexts["Next \(Words.nextDayLabel(today, adding: 3))"].waitForExistence(timeout: 10), "the footer")
    closeEditor(in: app)
    let records = try await server.repeatRecords(of: "Stop repeating")
    XCTAssertEqual(records.map { $0["interval"] as? Int }, [3], "the server's rule")
    app.terminate()
  }

  /// `Weekly`, then the next day's toggle: both days sent, in the server's words Sunday first.
  @MainActor
  func test_a_weekday() async throws {
    let today = try Wrapper.today()
    putTheSeedBackWhenDone()
    let app = try openTasks()
    try choose("Repeat…", fromTheMenuOf: "Repeat me", in: app)
    XCTAssertTrue(app.navigationBars["Repeat"].waitForExistence(timeout: 10), "the editor")
    try pick("Weekly", from: "Repeat", in: app)
    let todays = app.switches[Words.fullWeekday(today, adding: 0)]
    let next = app.switches[Words.fullWeekday(today, adding: 1)]
    XCTAssertTrue(waitUntilEnabled(next), "the toggles, once the form shows the answer")
    XCTAssertEqual(todays.value as? String, "1", "the slot's own weekday on")
    XCTAssertFalse(todays.isEnabled, "the last one on is held")
    next.tap()

    XCTAssertTrue(next.waitForValue("1", timeout: 10), "the next day on")
    XCTAssertTrue(waitUntilEnabled(next), "the form shows the answer")
    XCTAssertTrue(todays.isEnabled, "two on: neither is the last")
    let days = [0, 1].sorted { Self.weekdayNumber(today, adding: $0) < Self.weekdayNumber(today, adding: $1) }
      .map { Words.weekday(today, adding: $0) }
    // Under the sheet while it is up (D36): read before `Done`, within the notice's 8 seconds.
    XCTAssertTrue(
      app.showsNotice("Repeats every week on \(days.joined(separator: ", "))", timeout: 5), "the notice")
    closeEditor(in: app)
    app.terminate()
  }

  /// `Ends`, `On a date`: `Ends on` four weeks on; a day 35 days on picked in its calendar is sent as the end.
  @MainActor
  func test_ends_on_a_date() async throws {
    let today = try Wrapper.today()
    let server = try repeatsServer()
    putTheSeedBackWhenDone()
    let app = try openEditor(fromTheMarkOf: "Stop repeating")
    try pick("On a date", from: "Ends", in: app)
    let endsOn = app.staticTexts["Ends on"]
    XCTAssertTrue(endsOn.waitForExistence(timeout: 10), "Ends on")
    // A button while the calendar is closed, another kind of element while it is open: matched by its name alone.
    let date = app.datePickers.firstMatch.descendants(matching: .any)["Date Picker"]
    XCTAssertTrue(waitUntilEnabled(date), "the form shows the answer")
    XCTAssertEqual(date.value as? String, Self.withYear(today, adding: 28), "four weeks on")
    try await server.requireSoon("Stop repeating ending four weeks on") {
      try await server.repeatRecords(of: "Stop repeating").map { $0["until"] as? String }
        == [Words.iso(today, adding: 28)]
    }

    date.tap()
    try calendarDay(today, adding: 35, in: app).tap()
    try await server.requireSoon("Stop repeating ending 35 days on") {
      try await server.repeatRecords(of: "Stop repeating").map { $0["until"] as? String }
        == [Words.iso(today, adding: 35)]
    }
    // The calendar's popover closed by a tap outside it, on the form (its dismiss region covers the form).
    endsOn.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    XCTAssertTrue(app.buttons["Next Month"].waitForNonExistence(timeout: 10), "the calendar closed")
    XCTAssertTrue(date.waitForValue(Self.withYear(today, adding: 35), timeout: 10), "the day picked")
    XCTAssertTrue(
      app.staticTexts["Next \(Words.nextDayLabel(today, adding: 1))"].waitForExistence(timeout: 10),
      "still a next day")
    app.terminate()
  }

  // MARK: Blocked by…

  /// `Plan the trip`'s `⋯`, `Blocked by…`: the picker opens on its list, the keyboard down (compact width); `tiles`
  /// typed leaves `Order tiles`, which a tap checks; `Done` sends it, and the notice says the server's words with `Undo`,
  /// which takes the link off again, on the server too.
  @MainActor
  func test_blocked_by_a_search_a_pick_done_the_notice_and_undo() async throws {
    let server = try repeatsServer()
    putTheLinksBackWhenDone()
    let app = try openTasks()
    try choose("Blocked by…", fromTheMenuOf: "Plan the trip", in: app)
    let bar = app.navigationBars["Blocked by"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10), "the picker")
    XCTAssertTrue(bar.staticTexts["Plan the trip"].exists, "its subtitle, the to-do's words")
    XCTAssertTrue(option("Hang the shelf", in: app).waitForExistence(timeout: 10), "its list, filled")
    // After the list is up (the sheet has appeared): nothing takes the field at compact width, for a while either.
    // Measured on this screen: the field activated from code at compact width (the regular width's rule) takes no
    // keyboard, but its search turns active and draws its cancel button (iOS 26 names it `Close`), so that is read.
    let field = app.searchFields["Search Blocked by"]
    let cancel = bar.buttons["Close"]
    XCTAssertTrue(field.waitForExistence(timeout: 10), "the search field")
    XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 2), "the keyboard down as it opens")
    XCTAssertFalse(cancel.exists, "the search not active as it opens")
    field.tap()
    XCTAssertTrue(cancel.waitForExistence(timeout: 10), "the search active once he taps it, its Close drawn")
    field.typeText("tiles")
    let tiles = option("Order tiles", in: app)
    XCTAssertTrue(waitUntil { tiles.exists && !self.option("Hang the shelf", in: app).exists }, "only Order tiles")
    try tick(tiles, in: app)

    // From `Done` to `Undo` nothing waits but for what it reads: the notice comes only once the sheet has gone (the
    // change is sent on the way out) and lives 8 seconds from the answer, and each wait of UI automation's costs about
    // one.
    bar.buttons["Done"].tap()
    XCTAssertTrue(app.showsNotice("Blocked by Order tiles", timeout: 10), "the notice")
    // The row's own line, a button in the list (the notice is not in it): `Plan the trip` had no blocker before.
    let rowsLine = app.collectionViews.firstMatch.buttons["Blocked by Order tiles"]
    XCTAssertTrue(rowsLine.waitForExistence(timeout: 3), "the row's line with the answer")
    tapUndo(in: app)
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30))
    XCTAssertTrue(rowsLine.waitForNonExistence(timeout: 10), "the row's line gone with Undo")
    try await server.requireSoon("the seed's links", timeout: 30) {
      try await server.blockerLinks() == Self.seedLinks
    }
    app.terminate()
  }

  /// `Fix the door`'s picker: `Sand the door`, which waits on it, reads `Waits on this one` and takes no tick; with
  /// nothing changed `Done` sends nothing. The tap on it lands between two on `Order tiles` that each turned its check
  /// over, so it was not lost to the sheet's opening.
  @MainActor
  func test_a_loop_is_greyed_with_its_reason() async throws {
    let server = try repeatsServer()
    putTheLinksBackWhenDone()
    let before = try await server.blockerLinks()
    XCTAssertEqual(before, Self.seedLinks)
    let app = try openTasks()
    try choose("Blocked by…", fromTheMenuOf: "Fix the door", in: app)
    let bar = app.navigationBars["Blocked by"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10), "the picker")
    try growThePicker(in: app)
    let sand = option("Sand the door", in: app)
    XCTAssertTrue(waitUntilHittable(sand), "Sand the door listed")
    XCTAssertTrue(sand.staticTexts["Waits on this one"].exists, "its reason: \(sand.debugDescription)")
    let tiles = option("Order tiles", in: app)

    try tick(tiles, in: app)
    sand.tap()
    tiles.tap()
    XCTAssertTrue(waitUntil { tiles.exists && !tiles.isSelected }, "Order tiles' tick taken back")
    XCTAssertFalse(sand.isSelected, "the loop takes no tick")

    bar.buttons["Done"].tap()
    XCTAssertTrue(bar.waitForNonExistence(timeout: 10), "closed")
    XCTAssertFalse(app.buttons["Undo"].waitForExistence(timeout: 3), "nothing changed: no notice")
    let after = try await server.blockerLinks()
    XCTAssertEqual(after, before, "nothing was sent: the links are as they were")
    app.terminate()
  }

  /// `Sand the door`'s line, `Blocked by Fix the door`, a button: the Today tab, today's page, `Fix the door`'s line on
  /// screen where the page's end lets it come (a third of the way down if the page is long enough).
  @MainActor
  func test_one_blockers_line_opens_todays_page_at_the_line() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try openTasks()
    let sandsLine = app.buttons["Blocked by Fix the door"]
    try reach(sandsLine, in: app)
    sandsLine.tap()

    XCTAssertTrue(waitUntil { app.tabBars.buttons["Today"].isSelected }, "the Today tab")
    let fix = app.line("Fix the door")
    XCTAssertTrue(
      waitUntil(timeout: 15) { self.landed(fix, atAThird: true, in: app) },
      "Fix the door's line landed: \(fix.exists ? "\(fix.frame)" : "not on screen"), \(Self.thirdDown(in: app))")
    keepScreenshot("the line opened, today")
    // The day's header scrolled away with the page's top: today's page, read once back at the top.
    app.scrollToTheTop()
    XCTAssertTrue(app.buttons[dayHeader(today)].waitForExistence(timeout: 10), "today's page")
    app.terminate()
  }

  /// `Hang the shelf`'s line, `Blocked by 2`, a menu of its blockers' titles in link order; `Measure the wall` opens
  /// tomorrow's page on the Today tab, its line on screen.
  @MainActor
  func test_the_menu_of_two_opens_tomorrows_line() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try openTasks()
    let menu = app.buttons["Blocked by 2"]
    try reach(menu, in: app)
    menu.tap()
    let tiles = app.buttons["Order tiles"]
    let wall = app.buttons["Measure the wall"]
    XCTAssertTrue(wall.waitForExistence(timeout: 10), "the menu")
    XCTAssertTrue(tiles.exists, "Order tiles in the menu")
    XCTAssertLessThan(tiles.frame.minY, wall.frame.minY, "in link order")
    wall.tap()

    XCTAssertTrue(waitUntil { app.tabBars.buttons["Today"].isSelected }, "the Today tab")
    XCTAssertTrue(app.buttons[dayHeader(today, adding: 1)].waitForExistence(timeout: 10), "tomorrow's page")
    let measure = app.line("Measure the wall")
    XCTAssertTrue(
      waitUntil(timeout: 15) { self.landed(measure, atAThird: false, in: app) },
      "Measure the wall's line landed: \(measure.exists ? "\(measure.frame)" : "not on screen")")
    keepScreenshot("the line opened from the menu, tomorrow")
    app.terminate()
  }

  /// `Mount the mirror`'s blocker, `Buy paint`, has its line on `Errands`, a document page: its line is words, no
  /// control (D43).
  @MainActor
  func test_a_line_on_errands_is_words() throws {
    endTheAppFirstWhenDone()
    let app = try openTasks()
    // Found by its words whatever it is, then asked what it is.
    let mirrorsLine = app.collectionViews.firstMatch.descendants(matching: .any)
      .matching(NSPredicate(format: "label == %@", "Blocked by Buy paint")).firstMatch
    try reach(mirrorsLine, in: app)
    XCTAssertFalse(app.buttons["Blocked by Buy paint"].exists, "no button of it")
    XCTAssertEqual(mirrorsLine.elementType, .staticText, "static text: \(mirrorsLine.debugDescription)")
    XCTAssertTrue(app.buttons["Blocked by Fix the door"].exists, "while a line that opens is one")
    app.terminate()
  }

  /// The evidence of `tests/evidence/native-phase-1e3b/`, of the device's screen, at compact width only (an iPhone 17
  /// is compact in both orientations, so the picker's popover at regular width is not shown): light, the rows with
  /// their lines, the menu of two open, the picker keyboard down, a search, a tick, a loop's reason, the notice after a
  /// pick with `Undo` (tapped at once, then the seed's links waited for); dark, the rows, the menu of two and a loop's
  /// reason; the largest text size (the app's launch argument), light, the blocked rows and the picker at its large
  /// detent. The appearance is put back in a synchronous teardown block of its own.
  @MainActor
  func test_blocked_by_looks() async throws {
    let appearance = XCUIDevice.shared.appearance
    addTeardownBlock { XCUIDevice.shared.appearance = appearance }
    let server = try repeatsServer()
    putTheLinksBackWhenDone()
    XCUIDevice.shared.appearance = .light
    let app = try openTasks()
    try lookAtTheLines(in: app, named: "")

    try choose("Blocked by…", fromTheMenuOf: "Plan the trip", in: app)
    let bar = app.navigationBars["Blocked by"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10))
    XCTAssertTrue(option("Hang the shelf", in: app).waitForExistence(timeout: 10))
    XCTAssertFalse(app.keyboards.firstMatch.exists)
    keepScreenshot("picker")
    let field = app.searchFields["Search Blocked by"]
    field.tap()
    field.typeText("tiles")
    let tiles = option("Order tiles", in: app)
    XCTAssertTrue(waitUntil { tiles.exists && !self.option("Hang the shelf", in: app).exists })
    keepScreenshot("picker, search tiles")
    try tick(tiles, in: app)
    keepScreenshot("picker, order tiles ticked")
    bar.buttons["Done"].tap()
    // One screenshot between the notice and `Undo`, which is then tapped at once (the notice lives 8 seconds).
    XCTAssertTrue(app.showsNotice("Blocked by Order tiles", timeout: 10), "the notice")
    keepScreenshot("notice with undo")
    tapUndo(in: app)
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30))
    try await server.requireSoon("the seed's links", timeout: 30) {
      try await server.blockerLinks() == Self.seedLinks
    }

    try lookAtTheLoop(in: app, named: "")
    app.terminate()

    XCUIDevice.shared.appearance = .dark
    let dark = try openTasks()
    try lookAtTheLines(in: dark, named: ", dark")
    try lookAtTheLoop(in: dark, named: ", dark")
    dark.terminate()
    XCUIDevice.shared.appearance = .light

    let largest = try openTasks(arguments: [
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ])
    let shelf = largest.buttons["Blocked by 2"]
    try reach(shelf, in: largest)
    keepScreenshot("rows with lines, largest text")
    let sandLine = largest.buttons["Blocked by Fix the door"]
    try reach(sandLine, in: largest)
    keepScreenshot("rows with lines, largest text, lower")
    try choose("Blocked by…", fromTheMenuOf: "Fix the door", in: largest)
    XCTAssertTrue(largest.navigationBars["Blocked by"].waitForExistence(timeout: 10))
    XCTAssertTrue(
      largest.buttons["Sheet Grabber"].value as? String != "Half screen", "the large detent at the largest size")
    XCTAssertTrue(waitUntilHittable(option("Repeat me", in: largest)))
    keepScreenshot("picker, largest text")
    largest.navigationBars["Blocked by"].buttons["Done"].tap()
    XCTAssertTrue(largest.navigationBars["Blocked by"].waitForNonExistence(timeout: 10))
    largest.terminate()

    let after = try await server.blockerLinks()
    XCTAssertEqual(after, Self.seedLinks, "the seed's links at the end")
  }

  /// Today's rows with their `Blocked by` lines, then the menu of two opened and closed; screenshots named with `suffix`.
  @MainActor
  private func lookAtTheLines(in app: XCUIApplication, named suffix: String) throws {
    let menu = app.buttons["Blocked by 2"]
    try reach(app.buttons["Blocked by Fix the door"], in: app)
    XCTAssertTrue(waitUntilHittable(menu), "Hang the shelf's line on screen with Sand the door's")
    keepScreenshot("rows with lines\(suffix)")
    menu.tap()
    XCTAssertTrue(app.buttons["Measure the wall"].waitForExistence(timeout: 10), "the menu")
    keepScreenshot("menu of two\(suffix)")
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
    XCTAssertTrue(app.buttons["Measure the wall"].waitForNonExistence(timeout: 10), "the menu closed")
  }

  /// `Fix the door`'s picker at its large detent, `Sand the door` greyed with `Waits on this one`; closed with nothing
  /// changed. A screenshot named with `suffix`.
  @MainActor
  private func lookAtTheLoop(in app: XCUIApplication, named suffix: String) throws {
    try choose("Blocked by…", fromTheMenuOf: "Fix the door", in: app)
    let bar = app.navigationBars["Blocked by"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10))
    try growThePicker(in: app)
    let sand = option("Sand the door", in: app)
    XCTAssertTrue(waitUntilHittable(sand))
    XCTAssertTrue(sand.staticTexts["Waits on this one"].exists)
    keepScreenshot("picker, a loop's reason\(suffix)")
    bar.buttons["Done"].tap()
    XCTAssertTrue(bar.waitForNonExistence(timeout: 10))
    XCTAssertFalse(app.buttons["Undo"].waitForExistence(timeout: 3), "nothing changed: no notice")
  }

  // MARK: How it looks

  /// The evidence of `tests/evidence/native-phase-1e3a/`, of the device's screen: light, the rows with their marks, the
  /// editor off, from the mark (weekly on two days), the `Repeat` menu open, with an end date at the large detent, the
  /// number pad with its `Done`; a change's notice with `Undo`, then that row's `⋯` menu, swipe and `More` and context
  /// menu with `Repeat · Every week…`; dark, the rows and the editor; the largest text size (the app's launch argument),
  /// light, the rows (the mark under the words, after a tag or alone) and the editor at its large detent (the toggles in
  /// two lines). The appearance is put back in a synchronous teardown block of its own.
  @MainActor
  func test_the_editor_as_it_looks() async throws {
    let appearance = XCUIDevice.shared.appearance
    addTeardownBlock { XCUIDevice.shared.appearance = appearance }
    let server = try repeatsServer()
    putTheSeedBackWhenDone()
    XCUIDevice.shared.appearance = .light
    let app = try openTasks()
    XCTAssertTrue(mark(of: "Take vitamins", in: app).waitForExistence(timeout: 10))
    keepScreenshot("rows")

    try choose("Repeat…", fromTheMenuOf: "Repeat me", in: app)
    XCTAssertTrue(app.navigationBars["Repeat"].waitForExistence(timeout: 10))
    XCTAssertTrue(waitUntilHittable(picker("Repeat", in: app)))
    keepScreenshot("editor, off")
    closeEditor(in: app)

    mark(of: "Water the fern", in: app).tap()
    XCTAssertTrue(waitUntilHittable(app.switches["Sunday"]), "the toggles")
    keepScreenshot("editor, weekly on two days")
    picker("Repeat", in: app).tap()
    XCTAssertTrue(app.buttons["Yearly"].waitForExistence(timeout: 10), "the menu")
    keepScreenshot("editor, repeat menu")
    // Weekly again, which it is: nothing is sent, so the read-only seed keeps both weekdays for the shots after.
    app.buttons["Weekly"].tap()
    XCTAssertTrue(app.buttons["Yearly"].waitForNonExistence(timeout: 10))
    try await server.requireSoon("Water the fern still weekly on two weekdays") {
      let records = try await server.repeatRecords(of: "Water the fern")
      return records.count == 1 && records[0]["every"] as? String == "week"
        && (records[0]["weekdays"] as? [Int])?.count == 2
    }
    closeEditor(in: app)

    mark(of: "Take vitamins", in: app).tap()
    XCTAssertTrue(app.navigationBars["Repeat"].waitForExistence(timeout: 10))
    let grabber = app.buttons["Sheet Grabber"]
    XCTAssertTrue(grabber.waitForExistence(timeout: 10))
    let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -400)))
    XCTAssertTrue(waitUntil { grabber.value as? String != "Half screen" }, "the large detent")
    XCTAssertTrue(waitUntilHittable(app.staticTexts["Ends on"]))
    keepScreenshot("editor, ends on a date, large")
    closeEditor(in: app)

    mark(of: "Stop repeating", in: app).tap()
    let field = app.textFields["Every how many"]
    XCTAssertTrue(waitUntilEnabled(field))
    field.tap()
    XCTAssertTrue(app.toolbars.buttons["Done"].waitForExistence(timeout: 10), "the keyboard's Done")
    keepScreenshot("editor, number pad")
    // The text unchanged: nothing is sent.
    app.toolbars.buttons["Done"].tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10))
    closeEditor(in: app)

    try choose("Repeat…", fromTheMenuOf: "Repeat me", in: app)
    XCTAssertTrue(app.navigationBars["Repeat"].waitForExistence(timeout: 10))
    try pick("Weekly", from: "Repeat", in: app)
    XCTAssertTrue(waitUntilEnabled(picker("Repeat", in: app)))
    closeEditor(in: app)
    XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 10), "the notice")
    keepScreenshot("notice with undo")
    XCTAssertEqual(mark(of: "Repeat me", in: app).label, "Repeats every week", "the row's mark after the change")

    app.buttons["Actions for Repeat me"].tap()
    XCTAssertTrue(app.buttons["Repeat · Every week…"].waitForExistence(timeout: 10), "⋯'s third group")
    keepScreenshot("menu, repeat every week")
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
    XCTAssertTrue(app.buttons["Repeat · Every week…"].waitForNonExistence(timeout: 10))

    let repeatMe = words("Repeat me", in: app)
    openSwipe(of: repeatMe, in: app)
    keepScreenshot("swipe")
    swipeMore(in: app).tap()
    XCTAssertTrue(app.buttons["Repeat · Every week…"].waitForExistence(timeout: 10), "More's sheet")
    keepScreenshot("more")
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
    XCTAssertTrue(app.buttons["Repeat · Every week…"].waitForNonExistence(timeout: 10))

    repeatMe.press(forDuration: 1.2)
    XCTAssertTrue(app.buttons["Repeat · Every week…"].waitForExistence(timeout: 10), "the context menu")
    keepScreenshot("context menu")
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
    XCTAssertTrue(app.buttons["Repeat · Every week…"].waitForNonExistence(timeout: 10))
    app.terminate()

    XCUIDevice.shared.appearance = .dark
    let dark = try openTasks()
    XCTAssertTrue(mark(of: "Take vitamins", in: dark).waitForExistence(timeout: 10))
    keepScreenshot("rows, dark")
    mark(of: "Water the fern", in: dark).tap()
    XCTAssertTrue(waitUntilHittable(dark.switches["Sunday"]))
    keepScreenshot("editor, dark")
    dark.terminate()
    XCUIDevice.shared.appearance = .light

    let largest = try openTasks(arguments: [
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ])
    // D46 as ruled: from the accessibility sizes the mark stands under the words, after the tag.
    let mumWords = largest.collectionViews.staticTexts["Call mum"]
    let tag = largest.collectionViews.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Was due'")).firstMatch
    let mumMark = mark(of: "Call mum", prefix: true, in: largest)
    XCTAssertTrue(
      waitUntil {
        mumWords.exists && tag.exists && mumMark.exists && tag.frame.minY >= mumWords.frame.maxY - 1
          && mumMark.frame.minX >= tag.frame.maxX - 1 && mumMark.frame.minY < tag.frame.maxY
      }, "the tag under the words, the mark after it: \(mumWords.frame), \(tag.frame), \(mumMark.frame)")
    keepScreenshot("rows, largest text")
    // `Call mum`'s row, its tag and its mark, lifted from under the tab bar.
    let list = largest.collectionViews.firstMatch
    let low = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
    low.press(forDuration: 0.05, thenDragTo: low.withOffset(CGVector(dx: 0, dy: -350)))
    XCTAssertTrue(waitUntilHittable(mumMark), "Call mum's mark on screen")
    keepScreenshot("a row with a tag, largest text")
    list.swipeDown()
    list.swipeDown()
    let stopWords = largest.collectionViews.staticTexts["Stop repeating"]
    let stopMark = mark(of: "Stop repeating", in: largest)
    XCTAssertTrue(
      waitUntil {
        stopWords.exists && stopMark.exists && stopMark.frame.minY >= stopWords.frame.maxY - 1
      }, "a mark with no tag under the words: \(stopWords.frame), \(stopMark.frame)")
    mark(of: "Water the fern", in: largest).tap()
    let sunday = largest.switches["Sunday"]
    let saturday = largest.switches["Saturday"]
    XCTAssertTrue(waitUntilHittable(sunday))
    XCTAssertTrue(
      largest.buttons["Sheet Grabber"].value as? String != "Half screen", "the large detent at the largest size")
    XCTAssertGreaterThan(saturday.frame.minY, sunday.frame.maxY - 1, "D48: the toggles in two lines")
    keepScreenshot("editor, largest text")
    largest.terminate()
  }

  // MARK: Helpers

  private func repeatsServer() throws -> SeededServer {
    SeededServer(base: try Wrapper.value("DAYTHREAD_REPEATS_SERVER_URL"))
  }

  /// The app on the repeats server, a store of its own, on the Tasks tab with `Today`'s rows drawn.
  @MainActor
  private func openTasks(arguments: [String] = []) throws -> XCUIApplication {
    let app = XCUIApplication.daythread(server: try repeatsServer().base, store: Wrapper.storeName())
    app.launchArguments += arguments
    app.launch()
    let tab = app.tabBars.buttons["Tasks"]
    XCTAssertTrue(tab.waitForExistence(timeout: 30))
    tab.tap()
    XCTAssertTrue(app.buttons["Mark Repeat me done"].waitForExistence(timeout: 30), "Today's rows")
    return app
  }

  /// The app on Tasks, the editor of the to-do with these words opened by its mark.
  @MainActor
  private func openEditor(fromTheMarkOf title: String) throws -> XCUIApplication {
    let app = try openTasks()
    let found = mark(of: title, in: app)
    XCTAssertTrue(found.waitForExistence(timeout: 10), "\(title)'s mark")
    found.tap()
    XCTAssertTrue(app.navigationBars["Repeat"].waitForExistence(timeout: 10), "the editor")
    return app
  }

  /// The repeat mark of the row with these words (the words' element's label, or its start with `prefix`).
  @MainActor
  private func mark(of title: String, prefix: Bool = false, in app: XCUIApplication) -> XCUIElement {
    let predicate = NSPredicate(format: prefix ? "label BEGINSWITH %@" : "label == %@", title)
    return app.collectionViews.firstMatch.cells.containing(predicate).buttons.matching(identifier: "repeat").firstMatch
  }

  /// A row's words as VoiceOver reads them: one element inside the list.
  @MainActor
  private func words(_ label: String, in app: XCUIApplication) -> XCUIElement {
    app.collectionViews.firstMatch.otherElements.matching(NSPredicate(format: "label == %@", label)).firstMatch
  }

  /// One of the editor's menu pickers, a pop-up button read as `<row>, <value>`.
  @MainActor
  private func picker(_ row: String, in app: XCUIApplication) -> XCUIElement {
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(row), ")).firstMatch
  }

  /// The picker of `row` opened once it takes a touch (the form is held while a change is out), then `value` chosen.
  @MainActor
  private func pick(_ value: String, from row: String, in app: XCUIApplication) throws {
    let control = picker(row, in: app)
    XCTAssertTrue(waitUntilEnabled(control), "\(row) can be changed")
    control.tap()
    let item = app.buttons[value]
    XCTAssertTrue(item.waitForExistence(timeout: 10), "\(row)'s menu holds \(value)")
    item.tap()
  }

  /// The sheet's `Done`, and the sheet gone.
  @MainActor
  private func closeEditor(in app: XCUIApplication) {
    let bar = app.navigationBars["Repeat"]
    bar.buttons["Done"].tap()
    XCTAssertTrue(bar.waitForNonExistence(timeout: 10), "the editor closed")
  }

  /// `⋯` of the row with these words tapped, then the item with this title.
  @MainActor
  private func choose(_ item: String, fromTheMenuOf title: String, in app: XCUIApplication) throws {
    let more = app.buttons["Actions for \(title)"]
    try reach(more, in: app)
    more.tap()
    let choice = app.buttons[item]
    // From the accessibility sizes the menu is taller than the screen: its third group is scrolled to.
    var scrolls = 0
    while !choice.waitForExistence(timeout: 3), scrolls < 4 {
      app.staticTexts["Another day"].firstMatch.swipeUp()
      scrolls += 1
    }
    XCTAssertTrue(choice.exists, "⋯'s menu holds \(item)")
    choice.tap()
  }

  /// Drags the Tasks list a little at a time (down when the element stands above the bar, else up) until the element is
  /// wholly between the navigation bar and the tab bar and takes a touch: today's page holds more rows than the
  /// screen, and at the largest text size a row is about a third of it.
  @MainActor
  private func reach(
    _ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
  ) throws {
    let list = app.collectionViews.firstMatch
    XCTAssertTrue(list.waitForExistence(timeout: 10), "the list", file: file, line: line)
    for _ in 0..<12 {
      // Read at once first: a predicate's wait of a second can end before it is evaluated again.
      if onScreen(element, in: app) || waitUntil(timeout: 2, { self.onScreen(element, in: app) }) { return }
      let down = element.exists && element.frame.minY < app.navigationBars.firstMatch.frame.maxY
      let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
      start.press(
        forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: down ? 220 : -220)), withVelocity: .slow,
        thenHoldForDuration: 0.1)
    }
    XCTAssertTrue(
      onScreen(element, in: app), "\(element) on screen: \(element.exists ? "\(element.frame)" : "none")",
      file: file, line: line)
  }

  /// Whether the element takes a touch and is wholly under the navigation bar and above the tab bar.
  @MainActor
  private func onScreen(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
    guard element.exists, element.isHittable else { return false }
    let top = app.navigationBars.firstMatch.frame.maxY
    let tabs = app.tabBars.firstMatch
    let bottom = tabs.exists ? tabs.frame.minY : app.windows.firstMatch.frame.maxY
    return element.frame.minY >= top - 1 && element.frame.maxY <= bottom + 1
  }

  /// A day page's line after a jump: on screen, and with `atAThird` its words' top within 30 points of a third of the
  /// way down the list's area (the row's top stands there; its words a few points lower). Without it, only on screen:
  /// a short page cannot bring a line that far down (the jump goes as far as the content allows).
  @MainActor
  private func landed(_ line: XCUIElement, atAThird: Bool, in app: XCUIApplication) -> Bool {
    onScreen(line, in: app) && (!atAThird || abs(line.frame.minY - Self.thirdDown(in: app)) < 30)
  }

  /// A third of the way down the list's area under the navigation bar and above the tab bar: where a jump puts a row's
  /// top (`MorningUITests`).
  @MainActor
  private static func thirdDown(in app: XCUIApplication) -> CGFloat {
    let top = app.navigationBars.firstMatch.frame.maxY
    let tabs = app.tabBars.firstMatch
    let bottom = tabs.exists ? tabs.frame.minY : app.windows.firstMatch.frame.maxY
    return top + (bottom - top) / 3
  }

  /// The picker's row with these words: a cell labelled with them (then `, <reason>` when it has one). The Tasks rows
  /// behind the sheet hold the same words as static text but their cells have no label, so the label tells them apart.
  @MainActor
  private func option(_ title: String, in app: XCUIApplication) -> XCUIElement {
    app.cells.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", title, "\(title), ")).firstMatch
  }

  /// A picker row tapped once it takes a touch, and its check waited for: a tap that follows the sheet's opening can
  /// be lost, so nothing goes on before the row reads selected.
  @MainActor
  private func tick(_ row: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line)
    throws
  {
    XCTAssertTrue(waitUntilHittable(row), "\(row) can be touched", file: file, line: line)
    row.tap()
    XCTAssertTrue(
      waitUntil { row.exists && row.isSelected }, "the row ticked: \(row.debugDescription)", file: file, line: line)
  }

  /// The picker's sheet dragged by its grabber to the large detent, so its first rows all show.
  @MainActor
  private func growThePicker(in app: XCUIApplication) throws {
    let grabber = app.buttons["Sheet Grabber"]
    XCTAssertTrue(grabber.waitForExistence(timeout: 10), "the sheet's grabber")
    guard grabber.value as? String == "Half screen" else { return }
    let start = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -400)))
    XCTAssertTrue(waitUntil { grabber.value as? String != "Half screen" }, "the large detent")
  }

  /// The notice's `Undo`, tapped as soon as it is there: an action's notice lives 8 seconds.
  @MainActor
  private func tapUndo(in app: XCUIApplication) {
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.waitForExistence(timeout: 5), "the notice offers Undo")
    undo.tap()
  }

  /// A row's trailing swipe opened as a person does it: a press, a drag of 220 points leftwards, let go.
  @MainActor
  private func openSwipe(of row: XCUIElement, in app: XCUIApplication) {
    XCTAssertTrue(waitUntilHittable(row), "the row \(row) can be touched")
    let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
    start.press(
      forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -220, dy: 0)), withVelocity: .slow,
      thenHoldForDuration: 0)
    XCTAssertTrue(swipeMore(in: app).waitForExistence(timeout: 5), "the swipe opens")
  }

  /// The swipe's own `More`, inside the list (the navigation bar's overflow button has the same name).
  @MainActor
  private func swipeMore(in app: XCUIApplication) -> XCUIElement {
    app.collectionViews.firstMatch.buttons["More"]
  }

  @MainActor
  private func waitUntilEnabled(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
    waitUntil(timeout: timeout) { element.exists && element.isEnabled }
  }

  @MainActor
  private func waitUntilHittable(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
    waitUntil(timeout: timeout) { element.exists && element.isHittable }
  }

  /// Waits up to `timeout` seconds for `holds`.
  @MainActor
  private func waitUntil(timeout: TimeInterval = 10, _ holds: @escaping () -> Bool) -> Bool {
    let check = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in holds() }, object: nil)
    return XCTWaiter.wait(for: [check], timeout: timeout) == .completed
  }

  /// The date picker's value for the day `days` on: `Jan 4, 2027`, the year always.
  private static func withYear(_ today: Date, adding days: Int) -> String {
    "\(Words.calendarMonthDay(today, adding: days)), \(Words.iso(today, adding: days).prefix(4))"
  }

  /// The weekday of the day `days` on, 0 for Sunday, as the server numbers them.
  private static func weekdayNumber(_ today: Date, adding days: Int) -> Int {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar.component(.weekday, from: calendar.date(byAdding: .day, value: days, to: today)!) - 1
  }

  // MARK: Putting the seed back

  /// The app ended in a synchronous teardown block of its own, before a block added earlier asks the server: an async
  /// teardown block on the main actor never runs after a failure that stopped the test, and the run then hangs in
  /// `Tear Down` (`DraftUITests`).
  private func endTheAppFirstWhenDone() {
    addTeardownBlock { XCUIApplication().terminate() }
  }

  /// Runs `restore` when the test ends, after the app has ended; a restore that fails stops the class.
  private func restoreWhenDone(_ what: String, _ restore: @escaping @Sendable () async throws -> Void) {
    let testName = name
    let server = try? repeatsServer()
    addTeardownBlock {
      do {
        try await restore()
      } catch {
        let said = "\(testName) could not put \(what) back (\(error))"
        Self.seedChangedBy.withLock { if $0 == nil { $0 = said } }
        // Once more if the first try fails: a server blip would let the class run on a changed seed after a restart.
        var marked = (try? await server?.markSeedChanged(said, page: "repeats-seed-changed")) != nil
        if !marked { marked = (try? await server?.markSeedChanged(said, page: "repeats-seed-changed")) != nil }
        XCTFail("\(said); the seed is changed for the rest of this run\(marked ? "" : " (the server was not told)")")
      }
    }
    endTheAppFirstWhenDone()
  }

  /// The seed's repeats, when a test changed them: `Repeat me` with none (`set-todo-repeat` of `null`) and `Stop
  /// repeating` daily, interval 1, from its day, no end (its rule sent again), read back from the server.
  private func putTheSeedBackWhenDone() {
    guard let server = try? repeatsServer() else { return endTheAppFirstWhenDone() }
    restoreWhenDone("the repeats of Repeat me and Stop repeating") {
      let today = Words.iso(try Wrapper.today())
      let at = ISO8601DateFormatter.withFractionalSeconds.string(from: Date())
      if try await !server.repeatRecords(of: "Repeat me").isEmpty {
        try await server.require([
          "type": "set-todo-repeat", "taskId": try await server.repeatsTaskId("Repeat me"), "repeat": NSNull(),
          "today": today, "at": at,
        ])
      }
      if try await !server.holdsTheSeedsDailyRepeat() {
        try await server.require([
          "type": "set-todo-repeat", "taskId": try await server.repeatsTaskId("Stop repeating"),
          "repeat": ["every": "day", "interval": 1, "from": "schedule"], "today": today, "at": at,
        ])
      }
      try await server.requireSoon("Repeat me with no repeat and Stop repeating daily") {
        let none = try await server.repeatRecords(of: "Repeat me").isEmpty
        let daily = try await server.holdsTheSeedsDailyRepeat()
        return none && daily
      }
    }
  }

  /// The seed's links (`ui-test.sh`), in order, as `blockerLinks()` words them.
  private static let seedLinks = [
    "Hang the shelf < Order tiles", "Hang the shelf < Measure the wall", "Mount the mirror < Buy paint",
    "Sand the door < Fix the door",
  ]

  /// The seed's four links, when a test changed them: every other link taken off its to-do and any of the four that is
  /// missing added again (`link-tasks`), then read back in order. A link added again goes last, so a seed link a test
  /// took off cannot be put back in its place: the read-back then fails and stops the class.
  private func putTheLinksBackWhenDone() {
    guard let server = try? repeatsServer() else { return endTheAppFirstWhenDone() }
    restoreWhenDone("the seed's links") {
      let at = ISO8601DateFormatter.withFractionalSeconds.string(from: Date())
      let held = try await server.blockerLinkIds()
      var wanted: [(blocked: String, blocker: String)] = []
      for words in Self.seedLinks {
        let titles = words.components(separatedBy: " < ")
        wanted.append((try await server.repeatsTaskId(titles[0]), try await server.repeatsTaskId(titles[1])))
      }
      let isWanted = { (link: (blocked: String, blocker: String)) in
        wanted.contains { $0.blocked == link.blocked && $0.blocker == link.blocker }
      }
      let extra = held.filter { !isWanted($0) }
      for blocked in Set(extra.map(\.blocked)) {
        try await server.require([
          "type": "link-tasks", "taskId": blocked, "add": [String](),
          "remove": extra.filter { $0.blocked == blocked }.map(\.blocker), "at": at,
        ])
      }
      for link in wanted where !held.contains(where: { $0.blocked == link.blocked && $0.blocker == link.blocker }) {
        try await server.require([
          "type": "link-tasks", "taskId": link.blocked, "add": [link.blocker], "remove": [String](), "at": at,
        ])
      }
      try await server.requireSoon("the seed's four links, in order") {
        try await server.blockerLinks() == Self.seedLinks
      }
    }
  }

  /// The screen as it is now, kept in the test's results under `name` (the evidence of `tests/evidence/`): the
  /// device's screen, so a menu, a sheet and the notice are in it.
  @MainActor
  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}

extension ISO8601DateFormatter {
  /// `Date.toISOString()`'s form, the command's `at`.
  fileprivate static var withFractionalSeconds: ISO8601DateFormatter {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }
}

extension SeededServer {
  /// The id of the to-do with these words.
  fileprivate func repeatsTaskId(_ title: String) async throws -> String {
    let found = try await task(title)
    guard let id = found["id"] as? String else { throw RestoreFailed("\(title) has no id") }
    return id
  }

  /// The repeat records the server holds for the to-do with these words (`workspace.todoRepeats`).
  fileprivate func repeatRecords(of title: String) async throws -> [[String: Any]] {
    let taskId = try await repeatsTaskId(title)
    let records = try await workspace().workspace["todoRepeats"] as? [[String: Any]] ?? []
    return records.filter { $0["taskId"] as? String == taskId }
  }

  /// The links the server holds (`workspace.links`), in order, as ids.
  fileprivate func blockerLinkIds() async throws -> [(blocked: String, blocker: String)] {
    Self.linkIds(in: try await workspace().workspace)
  }

  /// The links the server holds, in order, each `<blocked> < <blocker>` by the to-dos' words (`?` for an id of none),
  /// from one reading of the workspace.
  fileprivate func blockerLinks() async throws -> [String] {
    let held = try await workspace().workspace
    let tasks = held["tasks"] as? [[String: Any]] ?? []
    let title = { (id: String) in
      tasks.first { $0["id"] as? String == id }?["title"] as? String ?? "?"
    }
    return Self.linkIds(in: held).map { "\(title($0.blocked)) < \(title($0.blocker))" }
  }

  private static func linkIds(in workspace: [String: Any]) -> [(blocked: String, blocker: String)] {
    let held = workspace["links"] as? [[String: Any]] ?? []
    return held.map { ($0["blockedId"] as? String ?? "?", $0["blockerId"] as? String ?? "?") }
  }

  /// Whether `Stop repeating` repeats as seeded: one record, daily, interval 1, from its day, no weekdays, no end.
  fileprivate func holdsTheSeedsDailyRepeat() async throws -> Bool {
    let records = try await repeatRecords(of: "Stop repeating")
    guard records.count == 1, let record = records.first else { return false }
    return record["every"] as? String == "day" && record["interval"] as? Int == 1
      && record["from"] as? String == "schedule" && record["weekdays"] == nil
      && (record["until"] == nil || record["until"] is NSNull)
  }
}
