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
/// The helpers it shares with `DayRowSheetsUITests` are in `RepeatsSeed.swift`.
final class RepeatBlockerUITests: XCTestCase, RepeatsSeedTests {
  override func setUp() async throws {
    continueAfterFailure = false
    if let first = RepeatsSeed.changedBy.withLock({ $0 }) { throw SeedChanged(first: first) }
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
    let fix = app.line("Fix the door")
    // On the Tasks tab the day page is not on screen, so a dead line could not pass by the page's place alone.
    XCTAssertFalse(landed(fix, atAThird: true, in: app), "not already a third down before the tap")
    sandsLine.tap()

    XCTAssertTrue(waitUntil { app.tabBars.buttons["Today"].isSelected }, "the Today tab")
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
    // At this size the row may not be among the cells the list holds after the swipes (it was not on a Wednesday,
    // whose `Was due Sunday` tag is shorter): brought on screen before the tap.
    let fernMark = mark(of: "Water the fern", in: largest)
    try reach(fernMark, in: largest)
    fernMark.tap()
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
}
