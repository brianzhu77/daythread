import XCTest

/// A day row's `Repeat…` and `Blocked by…` (`native-phase-1.md` §18, slice 1e.3c) by real touches, on the repeats
/// server (`native/scripts/ui-test.sh`, port 3749, its seed unchanged): the repeat mark opening the repeat editor over
/// the day page, the circle's menu and the swipe's `More` opening the two sheets, their notices and `Undo`, the
/// `Blocked by` line opening a blocker's line (one, or from the menu of two), a line on a document page as words, a tap
/// on the rest of the marks still placing the caret, and how it all looks.
///
/// UI automation builds a list cell's elements from its views, not from the cell's `accessibilityElements`: the marks
/// are the drawn label (static text), the repeat's control an unnamed element and the line's an unnamed button. So the
/// repeat mark is touched at its glyph, read from the marks label's frame, and every test asserts which row it touched
/// by what opens. VoiceOver's elements (their order, labels and frames) are the editor's `RowVoiceOverTests` (M4).
///
/// A test that writes has the server put the seed back when it ends (`RepeatsSeed.swift`); a restore that does not
/// land stops this class and `RepeatBlockerUITests` both (one seed, one mark).
final class DayRowSheetsUITests: XCTestCase, RepeatsSeedTests {
  override func setUp() async throws {
    continueAfterFailure = false
    if let first = RepeatsSeed.changedBy.withLock({ $0 }) { throw SeedChanged(first: first) }
    if let first = try await repeatsServer().seedChangedMark(page: "repeats-seed-changed") {
      throw SeedChanged(first: first)
    }
  }

  // MARK: Repeat…

  /// `Stop repeating`'s mark: the editor of that row over the day page, no keyboard; `Weekly`: the notice under the
  /// sheet; `Done`; `Undo` at once; `Undone`, and the server's repeat daily again.
  @MainActor
  func test_the_repeat_mark_opens_the_editor_then_undo() async throws {
    let server = try repeatsServer()
    putTheSeedBackWhenDone()
    let app = try openToday()
    try tapRepeatMark(of: "Stop repeating", in: app)
    let bar = app.navigationBars["Repeat"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10), "the editor")
    XCTAssertTrue(bar.staticTexts["Stop repeating"].exists, "of the row whose mark was touched")
    XCTAssertFalse(app.keyboards.firstMatch.exists, "the keyboard down")
    XCTAssertEqual(picker("Repeat", in: app).label, "Repeat, Daily")

    try pick("Weekly", from: "Repeat", in: app)
    // From here to `Undo` nothing waits but for what it reads: the notice lives 8 seconds from the answer. It is said
    // under the sheet while the sheet is up (D36), its `Undo` reachable once the sheet goes.
    XCTAssertTrue(app.showsNotice("Repeats every week", timeout: 10), "the notice, under the sheet")
    bar.buttons["Done"].tap()
    tapUndo(in: app)
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30))
    try await server.requireSoon("Stop repeating daily again", timeout: 30) {
      try await server.holdsTheSeedsDailyRepeat()
    }
    app.terminate()
  }

  /// `Repeat me`'s circle held, `Repeat…`: its editor; `Daily` sent; the seed put back (no repeat) when it ends.
  @MainActor
  func test_repeat_from_the_circles_menu() async throws {
    let server = try repeatsServer()
    putTheSeedBackWhenDone()
    let app = try openToday()
    app.circle("Repeat me").press(forDuration: 1.2)
    let item = app.buttons["Repeat…"]
    XCTAssertTrue(item.waitForExistence(timeout: 10), "the circle's menu holds Repeat…")
    item.tap()
    let bar = app.navigationBars["Repeat"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10), "the editor")
    XCTAssertTrue(bar.staticTexts["Repeat me"].exists, "of the row whose circle was held")
    XCTAssertEqual(picker("Repeat", in: app).label, "Repeat, Off")

    try pick("Daily", from: "Repeat", in: app)
    XCTAssertTrue(app.showsNotice("Repeats every day", timeout: 10), "the notice, under the sheet")
    try await server.requireSoon("Repeat me daily", timeout: 30) {
      try await server.repeatRecords(of: "Repeat me").map { $0["every"] as? String } == ["day"]
    }
    closeEditor(in: app)
    app.terminate()
  }

  // MARK: Blocked by…

  /// `Plan the trip`'s swipe, `More`, `Blocked by…`: its picker; `Order tiles` ticked; `Done`; the notice and `Undo`
  /// with nothing between; `Undone`; the seed's links on the server.
  @MainActor
  func test_blocked_by_from_the_swipes_more() async throws {
    let server = try repeatsServer()
    putTheLinksBackWhenDone()
    let app = try openToday()
    let words = app.line("Plan the trip")
    try reach(words, in: app)
    words.swipeLeft()
    let more = swipeMore(in: app)
    XCTAssertTrue(more.waitForExistence(timeout: 10), "the swipe opens")
    more.tap()
    let item = app.buttons["Blocked by…"]
    XCTAssertTrue(item.waitForExistence(timeout: 10), "More holds Blocked by…")
    item.tap()
    let bar = app.navigationBars["Blocked by"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10), "the picker")
    XCTAssertTrue(bar.staticTexts["Plan the trip"].exists, "of the row swiped")
    let tiles = option("Order tiles", in: app)
    XCTAssertTrue(tiles.waitForExistence(timeout: 10), "its list, filled")
    try tick(tiles, in: app)

    // The picker's notice comes only once the sheet has gone (the change is sent on the way out): from `Done` to
    // `Undo`, nothing but the notice read.
    bar.buttons["Done"].tap()
    XCTAssertTrue(app.showsNotice("Blocked by Order tiles", timeout: 10), "the notice")
    tapUndo(in: app)
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30))
    try await server.requireSoon("the seed's links", timeout: 30) {
      try await server.blockerLinks() == Self.seedLinks
    }
    app.terminate()
  }

  // MARK: The line

  /// `Sand the door`'s line, `Blocked by Fix the door`: `Fix the door`'s line a third of the way down, on the same day.
  @MainActor
  func test_sand_the_door_jumps_to_fix_the_door() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try openToday()
    let sandsLine = try lineControl(of: "Sand the door", in: app)
    try reach(sandsLine, in: app)
    moveFixTheDoorOffTheLanding(keeping: sandsLine, in: app)
    sandsLine.tap()

    let fix = app.line("Fix the door")
    XCTAssertTrue(
      waitUntil(timeout: 15) { self.landed(fix, atAThird: true, in: app) },
      "Fix the door's line landed: \(fix.exists ? "\(fix.frame)" : "not on screen"), \(Self.thirdDown(in: app))")
    XCTAssertFalse(app.keyboards.firstMatch.exists, "the line takes no caret")
    keepScreenshot("the line opened, the same day")
    app.scrollToTheTop()
    XCTAssertTrue(app.buttons[dayHeader(today)].waitForExistence(timeout: 10), "still today's page")
    app.terminate()
  }

  /// `Hang the shelf`'s line, `Blocked by 2`: a menu of `Order tiles` then `Measure the wall`; `Measure the wall` opens
  /// tomorrow's page, its line on screen.
  @MainActor
  func test_hang_the_shelf_opens_tomorrows_line() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try openToday()
    let shelfsLine = try lineControl(of: "Hang the shelf", in: app)
    try reach(shelfsLine, in: app)
    shelfsLine.tap()
    let tiles = app.buttons["Order tiles"]
    let wall = app.buttons["Measure the wall"]
    XCTAssertTrue(wall.waitForExistence(timeout: 10), "the menu")
    XCTAssertTrue(tiles.exists, "Order tiles in the menu")
    XCTAssertLessThan(tiles.frame.minY, wall.frame.minY, "in link order")
    wall.tap()

    XCTAssertTrue(app.buttons[dayHeader(today, adding: 1)].waitForExistence(timeout: 10), "tomorrow's page")
    let measure = app.line("Measure the wall")
    XCTAssertTrue(
      waitUntil(timeout: 15) { self.landed(measure, atAThird: false, in: app) },
      "Measure the wall's line landed: \(measure.exists ? "\(measure.frame)" : "not on screen")")
    keepScreenshot("the line opened from the menu, tomorrow")
    app.terminate()
  }

  /// `Mount the mirror`'s blocker, `Buy paint`, has its line on `Errands`, a document page: its line is words with no
  /// control (D56), and a tap on them is a tap on the marks: the caret in the row's words. Writes nothing.
  @MainActor
  func test_mount_the_mirror_is_words() throws {
    endTheAppFirstWhenDone()
    let app = try openToday()
    let words = app.line("Mount the mirror")
    try reach(words, in: app)
    let cell = row("Mount the mirror", in: app)
    let marks = try marksLabel(of: "Mount the mirror", in: app)
    XCTAssertEqual(marks.label, "Blocked by Buy paint", "the words drawn")
    XCTAssertEqual(marks.elementType, .staticText)
    XCTAssertFalse(app.buttons["Blocked by Buy paint"].exists, "no button of it")
    XCTAssertEqual(unnamedButtons(in: cell).count, 0, "no control in the row: \(cell.debugDescription)")
    XCTAssertTrue(try lineControl(of: "Sand the door", in: app).exists, "while a line that opens has one")

    // Finding `Sand the door`'s control may have moved the list: the mirror's row is brought back first.
    try reach(words, in: app)
    try reach(marks, in: app)
    marks.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    XCTAssertTrue(
      waitUntil { (app.focusedLine.value as? String) == "Mount the mirror" },
      "the caret in Mount the mirror's words: \(app.focusedLine.exists ? "\(app.focusedLine.value ?? "")" : "none")")
    XCTAssertFalse(app.navigationBars["Blocked by"].exists, "no sheet")
    app.terminate()
  }

  /// A tap on `Call mum`'s date tag (`Was due …`, the repeat mark after it) puts the caret in its words, as before:
  /// only the mark itself opens the editor. Writes nothing, and leaves by ending the app, with no `Done`.
  @MainActor
  func test_a_tap_on_call_mums_date_tag_puts_the_caret_in_the_words() throws {
    endTheAppFirstWhenDone()
    let app = try openToday()
    let words = app.line("Call mum")
    try reach(words, in: app)
    let marks = try marksLabel(of: "Call mum", in: app)
    XCTAssertTrue(marks.label.hasPrefix("Was due"), "the tag leads the marks: \(marks.label)")
    try reach(marks, in: app)
    // On the tag's first letters, on its first line.
    marks.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 6, dy: min(marks.frame.height / 2, 8))).tap()
    XCTAssertTrue(
      waitUntil { (app.focusedLine.value as? String) == "Call mum" },
      "the caret in Call mum's words: \(app.focusedLine.exists ? "\(app.focusedLine.value ?? "")" : "none")")
    XCTAssertFalse(app.navigationBars["Repeat"].waitForExistence(timeout: 2), "no editor")
    app.terminate()
  }

  // MARK: How it looks

  /// The evidence of `tests/evidence/native-phase-1e3c/`, of the device's screen at compact width only (an iPhone 17 is
  /// compact in both orientations, so a sheet's popover at regular width is not shown): light, dark and the largest
  /// text size (the app's launch argument), each with `Stop repeating`'s row and its mark, `Sand the door` (a line of
  /// one), `Hang the shelf` (a line of two) and its menu, the pressed look (a long press on the mark and on the line,
  /// caught by the host's screenshots: printed `PRESSING` marks the time), and each sheet over the day page. Nothing is
  /// changed: each sheet is closed with nothing chosen. Then the real-screen checks the reviews left: a swipe begun on
  /// the menu form of the line, and the controls after a rotation (when the simulator turns the app). The appearance
  /// and the orientation are put back in a synchronous teardown block of their own.
  @MainActor
  func test_day_row_sheets_looks() async throws {
    let appearance = XCUIDevice.shared.appearance
    addTeardownBlock {
      XCUIDevice.shared.appearance = appearance
      XCUIDevice.shared.orientation = .portrait
    }
    let server = try repeatsServer()
    putTheSeedBackWhenDone()
    putTheLinksBackWhenDone()

    XCUIDevice.shared.appearance = .light
    let light = try openToday()
    try lookAtTheRows(in: light, named: "")
    try lookAtTheSheets(in: light, named: "")
    try swipeBegunOnTheMenu(in: light)
    try afterARotation(in: light)
    light.terminate()

    XCUIDevice.shared.appearance = .dark
    let dark = try openToday()
    try lookAtTheRows(in: dark, named: ", dark")
    try lookAtTheSheets(in: dark, named: ", dark")
    dark.terminate()
    XCUIDevice.shared.appearance = .light

    let largest = try openToday(arguments: [
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ])
    try lookAtTheRows(in: largest, named: ", largest text")
    try lookAtTheSheets(in: largest, named: ", largest text")
    largest.terminate()

    let links = try await server.blockerLinks()
    XCTAssertEqual(links, Self.seedLinks, "the seed's links at the end")
    let daily = try await server.holdsTheSeedsDailyRepeat()
    XCTAssertTrue(daily, "Stop repeating daily at the end")
  }

  /// `Stop repeating`'s row and mark, pressed; `Sand the door`'s line, pressed (its release opens `Fix the door`'s line
  /// on the page); `Hang the shelf`'s line and its menu. Screenshots named with `suffix`.
  @MainActor
  private func lookAtTheRows(in app: XCUIApplication, named suffix: String) throws {
    let stop = app.line("Stop repeating")
    try reach(stop, in: app)
    print("TREE Stop repeating\(suffix): \(row("Stop repeating", in: app).debugDescription)")
    keepScreenshot("rows with the repeat mark\(suffix)")
    let glyph = try repeatMarkPoint(of: "Stop repeating", in: app)
    print("PRESSING the repeat mark\(suffix) at \(ISO8601DateFormatter().string(from: Date()))")
    glyph.press(forDuration: 4)
    let bar = app.navigationBars["Repeat"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10), "a long press on the mark opens the editor on release")
    XCTAssertTrue(bar.staticTexts["Stop repeating"].exists)
    closeEditor(in: app)

    let sandsLine = try lineControl(of: "Sand the door", in: app)
    try reach(sandsLine, in: app)
    let shelfsLine = try lineControl(of: "Hang the shelf", in: app)
    try reach(shelfsLine, in: app)
    let onScreenTogether = onScreen(sandsLine, in: app)
    XCTAssertTrue(onScreenTogether || suffix == ", largest text", "both lines on screen")
    print("TREE Hang the shelf\(suffix): \(row("Hang the shelf", in: app).debugDescription)")
    keepScreenshot("rows with lines\(suffix)")
    shelfsLine.tap()
    XCTAssertTrue(app.buttons["Measure the wall"].waitForExistence(timeout: 10), "the menu")
    keepScreenshot("menu of two\(suffix)")
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
    XCTAssertTrue(app.buttons["Measure the wall"].waitForNonExistence(timeout: 10), "the menu closed")

    try reach(sandsLine, in: app)
    // Only where it differs from `rows with lines`: at the largest size the two lines are not on one screen.
    if !onScreenTogether { keepScreenshot("a line of one\(suffix)") }
    moveFixTheDoorOffTheLanding(keeping: sandsLine, in: app)
    print("PRESSING the line\(suffix) at \(ISO8601DateFormatter().string(from: Date()))")
    sandsLine.press(forDuration: 4)
    let fix = app.line("Fix the door")
    XCTAssertTrue(
      waitUntil(timeout: 15) { self.landed(fix, atAThird: true, in: app) }, "the release opens Fix the door's line")
    XCTAssertFalse(app.keyboards.firstMatch.exists, "the line takes no caret")
  }

  /// Each sheet over the day page, opened from a row and closed with nothing chosen: the editor from `Repeat me`'s
  /// circle, the picker from `Plan the trip`'s swipe and `More`.
  @MainActor
  private func lookAtTheSheets(in app: XCUIApplication, named suffix: String) throws {
    // Its row is above: `reach` drags toward a row it can see, and the list keeps none it has scrolled far past.
    app.scrollToTheTop()
    let repeatMe = app.circle("Repeat me")
    try reach(repeatMe, in: app)
    repeatMe.press(forDuration: 1.2)
    let repeatItem = app.buttons["Repeat…"]
    var scrolls = 0
    // From the accessibility sizes the menu is taller than the screen: its third group is scrolled to.
    while !repeatItem.waitForExistence(timeout: 3), scrolls < 4 {
      app.staticTexts["Another day"].firstMatch.swipeUp()
      scrolls += 1
    }
    repeatItem.tap()
    XCTAssertTrue(app.navigationBars["Repeat"].waitForExistence(timeout: 10), "the editor")
    XCTAssertTrue(waitUntilHittable(picker("Repeat", in: app)))
    keepScreenshot("editor over the day page\(suffix)")
    closeEditor(in: app)

    let trip = app.line("Plan the trip")
    try reach(trip, in: app)
    trip.swipeLeft()
    let more = swipeMore(in: app)
    XCTAssertTrue(more.waitForExistence(timeout: 10), "the swipe opens")
    more.tap()
    let item = app.buttons["Blocked by…"]
    XCTAssertTrue(item.waitForExistence(timeout: 10), "More holds Blocked by…")
    item.tap()
    let bar = app.navigationBars["Blocked by"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10), "the picker")
    XCTAssertTrue(option("Order tiles", in: app).waitForExistence(timeout: 10))
    keepScreenshot("picker over the day page\(suffix)")
    bar.buttons["Done"].tap()
    XCTAssertTrue(bar.waitForNonExistence(timeout: 10))
    XCTAssertFalse(app.buttons["Undo"].waitForExistence(timeout: 3), "nothing changed: no notice")
  }

  /// A drag leftwards begun on `Hang the shelf`'s line, the menu form, which opens on touch-down: recorded as what it
  /// did (the review's question), then put away.
  @MainActor
  private func swipeBegunOnTheMenu(in app: XCUIApplication) throws {
    let shelfsLine = try lineControl(of: "Hang the shelf", in: app)
    try reach(shelfsLine, in: app)
    let start = shelfsLine.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    start.press(
      forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -220, dy: 0)), withVelocity: .slow,
      thenHoldForDuration: 0)
    let menu = app.buttons["Measure the wall"].waitForExistence(timeout: 3)
    let swiped = swipeMore(in: app).exists
    print("SWIPE begun on the menu form: menu \(menu ? "opened" : "not opened"), swipe \(swiped ? "opened" : "not opened")")
    keepScreenshot("a swipe begun on the menu form")
    if menu { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap() }
    // An open swipe is closed by a swipe back on its row (a tap above it leaves it open, measured).
    if swiped { app.line("Hang the shelf").swipeRight() }
    XCTAssertTrue(app.buttons["Measure the wall"].waitForNonExistence(timeout: 10), "the menu put away")
    XCTAssertTrue(swipeMore(in: app).waitForNonExistence(timeout: 10), "the swipe put away")
  }

  /// The controls after the app turns to landscape and back (a relayout of the margins): each is touched and opens
  /// what it opens. Recorded as not shown when the simulator does not turn the app.
  @MainActor
  private func afterARotation(in app: XCUIApplication) throws {
    app.scrollToTheTop()
    let stop = app.line("Stop repeating")
    try reach(stop, in: app)
    let upright = stop.frame
    XCUIDevice.shared.orientation = .landscapeLeft
    let turned = waitUntil(timeout: 15) { stop.exists && abs(stop.frame.width - upright.width) > 1 }
    print("ROTATION: \(turned ? "the app turned" : "the simulator did not turn the app") (\(stop.frame) upright \(upright))")
    if turned { try touchBothControls(in: app, named: ", landscape") }
    XCUIDevice.shared.orientation = .portrait
    if turned {
      // The landscape touches opened `Fix the door`'s line, the page moved down to it and `Stop repeating`'s row went
      // off screen above: the window upright first, then the row brought back before its width is read.
      let window = app.windows.firstMatch
      XCTAssertTrue(waitUntil(timeout: 15) { window.frame.height > window.frame.width }, "the window upright")
      app.scrollToTheTop()
      try reach(stop, in: app)
      XCTAssertTrue(waitUntil(timeout: 15) { stop.exists && abs(stop.frame.width - upright.width) <= 1 }, "upright")
      try touchBothControls(in: app, named: ", upright after a rotation")
    }
  }

  /// `Stop repeating`'s mark opens its editor and `Sand the door`'s line opens `Fix the door`'s line.
  @MainActor
  private func touchBothControls(in app: XCUIApplication, named suffix: String) throws {
    app.scrollToTheTop()
    try reach(app.line("Stop repeating"), in: app)
    try tapRepeatMark(of: "Stop repeating", in: app)
    let bar = app.navigationBars["Repeat"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10), "the mark opens the editor\(suffix)")
    XCTAssertTrue(bar.staticTexts["Stop repeating"].exists)
    keepScreenshot("the mark touched\(suffix)")
    closeEditor(in: app)
    let sandsLine = try lineControl(of: "Sand the door", in: app)
    try reach(sandsLine, in: app)
    moveFixTheDoorOffTheLanding(keeping: sandsLine, in: app)
    sandsLine.tap()
    let fix = app.line("Fix the door")
    XCTAssertTrue(
      waitUntil(timeout: 15) { self.landed(fix, atAThird: true, in: app) }, "the line opens Fix the door's\(suffix)")
    keepScreenshot("the line touched\(suffix)")
  }

  // MARK: Helpers

  /// `Fix the door` is the row right above `Sand the door`: once `Sand the door`'s line is reached, `Fix the door` can
  /// already lie a third of the way down, where its jump puts it, and a dead line would pass. The list is moved, by
  /// slow drags, until it plainly does not, with the line still on screen; then that is asserted, before the tap.
  @MainActor
  private func moveFixTheDoorOffTheLanding(keeping control: XCUIElement, in app: XCUIApplication) {
    let fix = app.line("Fix the door")
    let start = app.collectionViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
    func drag(_ dy: CGFloat) {
      start.press(
        forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: dy)), withVelocity: .slow,
        thenHoldForDuration: 0.1)
    }
    // The rows moved down first; if that takes the line off the bottom, up past where they were.
    if landed(fix, atAThird: true, in: app) { drag(140) }
    if !onScreen(control, in: app) { drag(-280) }
    if landed(fix, atAThird: true, in: app) { drag(-140) }
    XCTAssertTrue(onScreen(control, in: app), "the line on screen: \(control.frame)")
    XCTAssertFalse(
      landed(fix, atAThird: true, in: app),
      "not already a third down: \(fix.exists ? "\(fix.frame)" : "none"), \(Self.thirdDown(in: app))")
  }

  /// The app on the repeats server, a store of its own, on today's page with its rows drawn.
  @MainActor
  private func openToday(arguments: [String] = []) throws -> XCUIApplication {
    let app = XCUIApplication.daythread(server: try repeatsServer().base, store: Wrapper.storeName())
    app.launchArguments += arguments
    app.launch()
    XCTAssertTrue(app.buttons[dayHeader(try Wrapper.today())].waitForExistence(timeout: 30), "today's title")
    XCTAssertTrue(app.line("Repeat me").waitForExistence(timeout: 30), "today's page")
    return app
  }

  /// The list's cell holding the line with these words.
  @MainActor
  private func row(_ words: String, in app: XCUIApplication) -> XCUIElement {
    let predicate = NSPredicate(
      format: "elementType == %d AND value == %@", XCUIElement.ElementType.textView.rawValue, words)
    return app.collectionViews.firstMatch.cells.containing(predicate).firstMatch
  }

  /// The row's marks as drawn: the static text under its words.
  @MainActor
  private func marksLabel(of words: String, in app: XCUIApplication) throws -> XCUIElement {
    let cell = row(words, in: app)
    let line = app.line(words)
    XCTAssertTrue(waitUntil { cell.exists && line.exists }, "the row \(words)")
    let under = cell.staticTexts.allElementsBoundByIndex
      .filter { $0.exists && !$0.frame.isEmpty && $0.frame.minY >= line.frame.maxY - 1 }
      .sorted { $0.frame.minY < $1.frame.minY }
    return try XCTUnwrap(under.first, "the marks under \(words): \(cell.debugDescription)")
  }

  /// The buttons in a cell with no name: the line's control is one (UI automation does not see its element).
  @MainActor
  private func unnamedButtons(in cell: XCUIElement) -> XCUIElementQuery {
    cell.buttons.matching(NSPredicate(format: "label == ''"))
  }

  /// The `Blocked by` line's control of the row with these words: the one unnamed button in its cell, lying on the
  /// marks label.
  @MainActor
  private func lineControl(of words: String, in app: XCUIApplication) throws -> XCUIElement {
    // At the largest size a row is a third of the screen and the list keeps no row it has scrolled far past: from the
    // top, the list is dragged down the page until it holds the row. Slow drags that hold before they lift: a swipe's
    // momentum carried the list past the row after it was found, and `reach` cannot tell which way a row it does not
    // hold lies (measured).
    if !app.line(words).exists {
      app.scrollToTheTop()
      let start = app.collectionViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
      for _ in 0..<15 where !app.line(words).waitForExistence(timeout: 1) {
        start.press(
          forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -220)), withVelocity: .slow,
          thenHoldForDuration: 0.1)
      }
      XCTAssertTrue(app.line(words).exists, "the row \(words)")
    }
    try reach(app.line(words), in: app)
    let cell = row(words, in: app)
    let control = unnamedButtons(in: cell).firstMatch
    XCTAssertTrue(control.waitForExistence(timeout: 10), "\(words)'s line control: \(cell.debugDescription)")
    let marks = try marksLabel(of: words, in: app)
    XCTAssertTrue(
      control.frame.intersects(marks.frame), "the control \(control.frame) lies on the marks \(marks.frame)")
    return control
  }

  /// The repeat glyph of a row whose marks line holds nothing before it: the glyph leads the marks label.
  @MainActor
  private func repeatMarkPoint(of words: String, in app: XCUIApplication) throws -> XCUICoordinate {
    // A coordinate tap lands wherever the point is: the row and its marks are brought on screen first.
    try reach(app.line(words), in: app)
    let marks = try marksLabel(of: words, in: app)
    try bringOnScreen(marks, in: app)
    return marks.coordinate(withNormalizedOffset: .zero)
      .withOffset(CGVector(dx: min(marks.frame.width / 2, 8), dy: min(marks.frame.height / 2, 8)))
  }

  /// `reach` by the frame alone: a row's marks label lies under its controls, so it is never hittable itself (measured:
  /// `reach` took the glyph's label for off screen and dragged it out of view). Dragged toward the screen until the
  /// label lies wholly under the navigation bar and above the tab bar.
  @MainActor
  private func bringOnScreen(_ element: XCUIElement, in app: XCUIApplication) throws {
    func inView() -> Bool {
      guard element.exists else { return false }
      let top = app.navigationBars.firstMatch.frame.maxY
      let tabs = app.tabBars.firstMatch
      let bottom = tabs.exists ? tabs.frame.minY : app.windows.firstMatch.frame.maxY
      return element.frame.minY >= top - 1 && element.frame.maxY <= bottom + 1
    }
    let start = app.collectionViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
    for _ in 0..<8 where !inView() {
      let down = element.exists && element.frame.minY < app.navigationBars.firstMatch.frame.maxY
      start.press(
        forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: down ? 160 : -160)), withVelocity: .slow,
        thenHoldForDuration: 0.1)
    }
    XCTAssertTrue(inView(), "\(element) on screen: \(element.exists ? "\(element.frame)" : "none")")
  }

  @MainActor
  private func tapRepeatMark(of words: String, in app: XCUIApplication) throws {
    try repeatMarkPoint(of: words, in: app).tap()
  }
}
