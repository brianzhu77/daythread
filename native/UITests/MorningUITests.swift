import UIKit
import XCTest

/// The strip above the page (`native-phase-1.md` §12): the events line, `Due soon` and `Not today · N`, with `Bring
/// back` and `Another day`, on the morning's own seeded server (`native/scripts/ui-test.sh`, port 3743). Each test that
/// acts has a to-do of its own and puts it back aside when it ends, so every test meets the seed as it was:
/// `Not today · 3`. Today is the server's, read from the wrapper.
final class MorningUITests: XCTestCase {
  /// Nothing listens on the discard port, so the app is offline.
  private static let noServer = "http://127.0.0.1:9"
  private static let eventsLine = "Lunch with Kathy · 10:30 AM Standup with Lu, +4 more"
  private static let longTitle = "Call the insurance company about the claim from last spring"

  override func setUp() {
    continueAfterFailure = false
  }

  override func tearDown() {
    XCUIDevice.shared.orientation = .portrait
  }

  // MARK: What shows

  @MainActor
  func test_the_three_parts_show_on_today() throws {
    let app = try open()

    XCTAssertTrue(app.buttons[Self.eventsLine].exists, "the events line, a button: the page has an Events heading")
    XCTAssertTrue(app.staticTexts["Due soon"].exists || app.staticTexts["DUE SOON"].exists, "Due soon's title")
    for row in ["Pay the gas bill, Due today", "Start the essay, Start today", "\(Self.longTitle), Due today"] {
      XCTAssertTrue(app.element(row).exists, "the Due soon row \"\(row)\"")
    }
    XCTAssertFalse(app.element("Return the library books, Was due \(Words.weekday(try Wrapper.today(), adding: -2))").exists,
      "a to-do with a row on today's page is not in today's Due soon")
    let notToday = app.buttons["Not today · 3"]
    XCTAssertTrue(notToday.exists, "Not today, folded")
    XCTAssertEqual(bringBacks(in: app).count, 0, "folded when the page opens")
    keepScreenshot("today", of: app)

    notToday.tap()
    for title in ["Fix the bike", "Bring me back later", "Plan me for later"] {
      XCTAssertTrue(app.element("\(title), Unscheduled").waitForExistence(timeout: 10), "the Not today row \(title)")
      let menu = app.buttons["More for \(title)"]
      XCTAssertTrue(menu.exists, "its menu")
      // A target of its own: a tap that misses its small symbol by a few points must not land on `Bring back`.
      XCTAssertGreaterThanOrEqual(min(menu.frame.width, menu.frame.height), 43.99, "\(title)'s menu: \(menu.frame.size)")
    }
    XCTAssertEqual(bringBacks(in: app).count, 3)
    keepScreenshot("not today, open", of: app)
    app.terminate()
  }

  @MainActor
  func test_a_long_title_puts_its_tag_under_it() throws {
    let app = try open()
    let row = app.element("\(Self.longTitle), Due today")
    XCTAssertTrue(row.exists)
    let words = row.staticTexts[Self.longTitle]
    let tag = row.staticTexts["Due today"]
    XCTAssertTrue(words.exists && tag.exists, "the row draws its words and its tag")
    XCTAssertGreaterThanOrEqual(tag.frame.minY, words.frame.maxY - 1, "the tag under the words: \(tag.frame), \(words.frame)")
    XCTAssertEqual(tag.frame.minX, words.frame.minX, accuracy: 1, "at the words' leading edge")
    // A short title keeps its tag on its line, at the end.
    let short = app.element("Pay the gas bill, Due today")
    XCTAssertEqual(short.staticTexts["Due today"].frame.midY, short.staticTexts["Pay the gas bill"].frame.midY, accuracy: 4)
    app.terminate()
  }

  @MainActor
  func test_yesterday_shows_due_soon_only() throws {
    let today = try Wrapper.today()
    let app = try open()
    app.navigationBars.buttons["Previous day"].tap()
    XCTAssertTrue(app.buttons[dayHeader(today, adding: -1)].waitForExistence(timeout: 30), "yesterday")

    let due = app.element("Return the library books, Was due \(Words.weekday(today, adding: -2))")
    XCTAssertTrue(due.waitForExistence(timeout: 30), "yesterday's Due soon: due the day before, its row on today")
    XCTAssertFalse(app.element("Pay the gas bill, Due today").exists, "due today is not due by yesterday")
    XCTAssertFalse(app.staticTexts["+4 more"].exists, "no events line")
    XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Not today")).firstMatch.exists,
      "no Not today")
    keepScreenshot("yesterday", of: app)
    app.terminate()
  }

  /// The morning's server has no model: the app's ask is answered with a failed draft, which it stores, and the draft's
  /// line says so above the strip (§13.10). `Retry` asks again, once: seen through the proxy in front of the morning's
  /// server (3746), which counts the asks it passes on. The line says `Preparing…` while that ask is out (too short to
  /// see against a server that answers at once; the app's unit tests hold it) and `Couldn’t draft` again after.
  @MainActor
  func test_a_failed_draft_says_couldnt_draft_with_retry() async throws {
    let counted = try Wrapper.value("DAYTHREAD_COUNTED_MORNING_SERVER_URL")
    let app = try open(server: counted)
    let couldNot = app.staticTexts["Couldn’t draft"]
    let retry = app.buttons["Retry"]
    XCTAssertTrue(couldNot.waitForExistence(timeout: 30), "the line's words")
    XCTAssertTrue(retry.exists, "with Retry")
    XCTAssertLessThan(couldNot.frame.maxY, app.buttons[Self.eventsLine].frame.minY, "above the strip")
    XCTAssertTrue(retry.isEnabled, "Retry can ask: online")
    keepScreenshot("couldn't draft, retry", of: app)
    // §13.4: `N more open` for a failed draft too, when the server's failed draft lists to-dos still offered.
    let offered = try await morningServer().offeredMoreOpen(today: try Wrapper.today())
    let fold = app.cells.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+ more open")).firstMatch
    if offered.isEmpty {
      XCTAssertFalse(fold.exists, "no fold: the failed draft offers nothing more")
    } else {
      for _ in 0..<3 where !fold.exists { app.collectionViews.firstMatch.swipeUp() }
      XCTAssertTrue(fold.exists, "the fold for the failed draft's \(offered)")
      XCTAssertEqual(fold.label, "\(offered.count) more open")
      app.scrollToTheTop()
    }
    // The failed draft is stored and stands: nothing asks again by itself.
    let before = try await Self.asks(through: counted)

    retry.tap()
    try await Self.waitForAsks(before + 1, through: counted)
    XCTAssertTrue(couldNot.waitForExistence(timeout: 30), "the second ask failed too")
    XCTAssertTrue(retry.waitForExistence(timeout: 10))
    try await Task.sleep(nanoseconds: 2_000_000_000)
    let after = try await Self.asks(through: counted)
    XCTAssertEqual(after, before + 1, "Retry asked exactly once")
    XCTAssertTrue(app.buttons[Self.eventsLine].exists, "the events line still there")
    XCTAssertTrue(app.staticTexts["Due soon"].exists || app.staticTexts["DUE SOON"].exists, "Due soon still there")
    XCTAssertTrue(app.buttons["Not today · 3"].exists, "Not today still there")
    app.terminate()
  }

  /// `Retry` offline is drawn disabled (the system's disabled look), not a button that does nothing: the failed draft
  /// stored by a launch on the morning's server, then a launch offline on the same store.
  @MainActor
  func test_retry_offline_is_disabled() throws {
    let store = Wrapper.storeName()
    let online = try open(store: store)
    XCTAssertTrue(online.staticTexts["Couldn’t draft"].waitForExistence(timeout: 30), "the failed draft, stored")
    XCTAssertTrue(online.buttons["Retry"].isEnabled, "enabled online")
    online.terminate()

    let app = XCUIApplication.daythread(server: Self.noServer, store: store)
    app.launch()
    XCTAssertTrue(app.staticTexts["Offline · showing what was last loaded"].waitForExistence(timeout: 30))
    XCTAssertTrue(app.staticTexts["Couldn’t draft"].waitForExistence(timeout: 30), "the stored failed draft, offline")
    let retry = app.buttons["Retry"]
    XCTAssertTrue(retry.exists, "Retry still drawn")
    XCTAssertFalse(retry.isEnabled, "Retry disabled offline")
    keepScreenshot("couldn't draft, retry disabled offline", of: app)
    app.terminate()
  }

  // MARK: The actions

  @MainActor
  func test_bring_back() async throws {
    let server = try morningServer()
    let today = try Wrapper.today()
    let title = "Fix the bike"
    putAsideWhenDone(title, on: server)
    let app = try open()

    app.buttons["Not today · 3"].tap()
    try bringBack(title, in: app).tap()
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.waitForExistence(timeout: 30), "the notice offers Undo")
    XCTAssertTrue(app.staticTexts["On today"].exists, "the notice")
    // Taken while the notice shows (6 seconds); everything else is read after.
    keepScreenshot("on today, with undo", of: app)

    XCTAssertTrue(app.buttons["Not today · 2"].waitForExistence(timeout: 30), "it leaves Not today")
    XCTAssertTrue(app.waitForLine(title), "its row on today's page")
    let paused = try await server.paused(title)
    XCTAssertFalse(paused, "not set aside on the server")
    try await server.waitForPlannedDay(of: title, Words.iso(today), timeout: 30)
    app.terminate()
  }

  @MainActor
  func test_undo_a_bring_back() async throws {
    let server = try morningServer()
    let title = "Bring me back later"
    putAsideWhenDone(title, on: server)
    let app = try open()

    app.buttons["Not today · 3"].tap()
    try bringBack(title, in: app).tap()
    // The notice lives 6 seconds: Undo is tapped as soon as it is there, and the server is read afterwards.
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.waitForExistence(timeout: 30), "offered while the server's slot is this action's")
    undo.tap()

    XCTAssertTrue(app.showsNotice("Undone", timeout: 30), "the notice")
    try await server.waitForPaused(title, timeout: 30)
    XCTAssertTrue(app.element("\(title), Unscheduled").waitForExistence(timeout: 30), "listed again")
    XCTAssertTrue(app.buttons["Not today · 3"].exists)
    app.terminate()
  }

  @MainActor
  func test_another_day() async throws {
    let server = try morningServer()
    let today = try Wrapper.today()
    let title = "Plan me for later"
    putAsideWhenDone(title, on: server)
    let app = try open()

    app.buttons["Not today · 3"].tap()
    let more = app.buttons["More for \(title)"]
    XCTAssertTrue(more.waitForExistence(timeout: 10))
    more.tap()
    let tomorrow = app.buttons["Tomorrow · \(Words.shortLabel(today, adding: 1))"]
    XCTAssertTrue(tomorrow.waitForExistence(timeout: 10), "the menu")
    XCTAssertTrue(app.staticTexts["Another day"].exists, "the group's title")
    XCTAssertTrue(app.buttons["Pick date…"].exists)
    keepScreenshot("menu", of: app)
    tomorrow.tap()

    XCTAssertTrue(app.showsNotice("Moved to \(Words.shortLabel(today, adding: 1))", timeout: 30), "the short notice")
    XCTAssertTrue(app.buttons["Not today · 2"].waitForExistence(timeout: 30), "it leaves Not today")
    try await server.waitForPlannedDay(of: title, Words.iso(today, adding: 1), timeout: 30)
    let paused = try await server.paused(title)
    XCTAssertFalse(paused)
    app.terminate()
  }

  /// `Pick date…` opens the calendar a row's does; today can be picked, and then it is `Bring back`.
  @MainActor
  func test_pick_date_from_the_menu() async throws {
    let server = try morningServer()
    let today = try Wrapper.today()
    let title = "Plan me for later"
    putAsideWhenDone(title, on: server)
    let app = try open()

    app.buttons["Not today · 3"].tap()
    let more = app.buttons["More for \(title)"]
    XCTAssertTrue(more.waitForExistence(timeout: 10))
    more.tap()
    let pick = app.buttons["Pick date…"]
    XCTAssertTrue(pick.waitForExistence(timeout: 10))
    pick.tap()
    let day = app.buttons.matching(
      NSPredicate(format: "label ENDSWITH %@", ", \(Words.calendarLabel(today, adding: 0))")).firstMatch
    XCTAssertTrue(day.waitForExistence(timeout: 10), "the calendar, today in it")
    keepScreenshot("calendar", of: app)
    day.tap()

    XCTAssertTrue(app.showsNotice("On today", timeout: 30), "today picked is Bring back")
    try await server.waitForPlannedDay(of: title, Words.iso(today), timeout: 30)
    app.terminate()
  }

  /// A strip action needs a connection (§12.4): offline it is not sent, nothing changes, and the notice says so.
  @MainActor
  func test_bring_back_with_no_server_is_not_done() throws {
    let store = Wrapper.storeName()
    try open(store: store).terminate()

    let app = XCUIApplication.daythread(server: Self.noServer, store: store)
    app.launch()
    XCTAssertTrue(app.staticTexts["Offline · showing what was last loaded"].waitForExistence(timeout: 30))
    app.buttons["Not today · 3"].tap()
    try bringBack("Fix the bike", in: app).tap()
    XCTAssertTrue(app.showsNotice("Not done · your text is kept", timeout: 60), "the notice")
    XCTAssertFalse(app.buttons["Undo"].exists, "nothing to undo")
    keepScreenshot("not done", of: app)
    XCTAssertTrue(app.element("Fix the bike, Unscheduled").exists, "still set aside")
    XCTAssertTrue(app.buttons["Not today · 3"].exists)
    app.terminate()
  }

  // MARK: How it looks

  /// Dark mode, and the largest accessibility text size, where `+N more` goes on a line of its own under the events
  /// line's words. The simulator's appearance is put back as it was.
  @MainActor
  func test_the_strip_in_dark_mode_and_at_the_largest_text_size() throws {
    let appearance = XCUIDevice.shared.appearance
    defer { XCUIDevice.shared.appearance = appearance }
    XCUIDevice.shared.appearance = .dark
    let dark = try open()
    keepScreenshot("today, dark", of: dark)
    dark.terminate()
    XCUIDevice.shared.appearance = appearance

    let largest = XCUIApplication.daythread(server: try morningServer().base, store: Wrapper.storeName())
    largest.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    largest.launch()
    let events = largest.buttons[Self.eventsLine]
    XCTAssertTrue(events.waitForExistence(timeout: 30), "the events line")
    let words = events.staticTexts["Lunch with Kathy · 10:30 AM Standup with Lu"]
    let more = events.staticTexts["+4 more"]
    XCTAssertGreaterThanOrEqual(more.frame.minY, words.frame.maxY - 1, "+4 more under the words")
    XCTAssertLessThanOrEqual(events.frame.maxX, largest.windows.firstMatch.frame.maxX, "not past the side")
    keepScreenshot("today, largest text", of: largest)
    largest.terminate()
  }

  @MainActor
  func test_the_strip_in_landscape() throws {
    let app = try open()
    let events = app.buttons[Self.eventsLine]
    let upright = events.frame.width
    XCUIDevice.shared.orientation = .landscapeLeft
    // Turned, the header is wider by far more than the side's safe areas take back: the line's width is past the
    // upright screen's, which also waits out the frames over which the rotation settles.
    let turned = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in events.frame.width > app.windows.firstMatch.frame.width }, object: nil)
    if XCTWaiter.wait(for: [turned], timeout: 15) != .completed {
      throw XCTSkip(
        "the simulator did not turn the app to landscape (the events line is \(events.frame.width) wide, \(upright) upright); the strip's width at each width is held by the app's unit test the_strip_takes_the_headers_width_inside_the_rows_margins")
    }
    // The app's own screenshot is taken in its upright frame and comes out cut; the screen's is the device's.
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = "today, landscape"
    attachment.lifetime = .keepAlways
    add(attachment)
    app.terminate()
  }

  /// `Due soon` has no fold (Corrections): with twenty rows the page starts below the screen's bottom. For the owner's
  /// judgement; the seventeen added are cancelled when the test ends, so they leave `Due soon`.
  @MainActor
  func test_twenty_due_soon_rows() async throws {
    let server = try morningServer()
    let today = try Wrapper.today()
    let titles = (1...17).map { "Due soon, \($0)" }
    addTeardownBlock {
      for title in titles {
        let task = try await server.task(title)
        try await server.send(["type": "task-status", "taskId": task["id"] as? String ?? "", "status": "cancelled"])
      }
    }
    // On a page of their own, three days back, so their rows (cancelled at the end) are on no page another test looks at.
    try await server.send(["type": "ensure-day", "date": Words.iso(today, adding: -3)])
    for title in titles {
      try await server.send([
        "type": "add-task", "pageId": "day:\(Words.iso(today, adding: -3))", "title": title,
        "deadlineOn": Words.iso(today),
      ])
    }
    let app = try open()
    let rows = app.otherElements.matching(NSPredicate(format: "label ENDSWITH %@", ", Due today"))
    let twenty = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in rows.count == 19 }, object: nil)
    // Nineteen `Due today` and `Start the essay`'s `Start today`.
    XCTAssertEqual(XCTWaiter.wait(for: [twenty], timeout: 30), .completed, "\(rows.count) rows due today")
    let firstRow = app.line("Return the library books")
    XCTAssertFalse(firstRow.exists && firstRow.isHittable, "the page starts below the screen's bottom")
    keepScreenshot("twenty due soon", of: app)
    app.terminate()
  }

  // MARK: The events rows (slice 1d.3a)

  /// The events line goes to the first events row (today's page has its `Events` heading, so no label row), a third of
  /// the way down the list's area under the navigation bar and above the tab bar, not animated.
  @MainActor
  func test_the_events_line_lands_on_the_first_events_row() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try open()
    let first = cell(Self.eventsRows(today)[0], in: app)
    let bar = app.navigationBars.firstMatch

    app.buttons[Self.eventsLine].tap()
    var third: CGFloat = 0
    let landed = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in
        third = Self.thirdDown(in: app)
        return first.exists && abs(first.frame.minY - third) < 30
      }, object: nil)
    XCTAssertEqual(
      XCTWaiter.wait(for: [landed], timeout: 15), .completed,
      "the first events row a third down (\(third)): \(first.exists ? "\(first.frame)" : "not on screen") under \(bar.frame)")
    keepScreenshot("the events line landed on the first events row", of: app)
  }

  /// The rows under today's `Events` heading, before his own lines of that section (`Standup with Lu`, `Dentist`, whose
  /// chips are in it, are no rows): all-day first, then by the time. A row with a tap is a button; the one on a document
  /// page (the app has no such page) is not. Brought on screen by the events line, which lands on them.
  @MainActor
  func test_the_events_rows_show_with_their_time_title_and_place() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try open()
    try showTheEventsRows(in: app)

    let labels = try cellLabels(in: app, from: "Events", count: 6)
    XCTAssertEqual(Array(labels.dropFirst().prefix(4)), Self.eventsRows(today), "the rows after the heading")
    XCTAssertTrue(labels[5].hasPrefix("Standup with Lu"), "then his line: \(labels[5])")
    XCTAssertEqual(
      try Self.eventsRows(today).map { try isButton(cell($0, in: app)) }, [true, true, false, true],
      "a button when its line is on a live day page")
    keepScreenshot("today's events rows under Events", of: app)
  }

  /// A row whose line is on another day's page opens that day at the line; the Today tab comes back.
  @MainActor
  func test_a_row_on_another_day_opens_it_at_the_line() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try open()
    try showTheEventsRows(in: app)

    cell(Self.eventsRows(today)[0], in: app).tap()
    XCTAssertTrue(app.buttons[dayHeader(today, adding: -1)].waitForExistence(timeout: 30), "yesterday")
    let lunch = app.textViews.matching(NSPredicate(format: "value BEGINSWITH %@", "Lunch with Kathy")).firstMatch
    XCTAssertTrue(lunch.waitForExistence(timeout: 10), "its line")
    XCTAssertTrue(waitUntilOnScreen(lunch, in: app), "its line on screen: \(lunch.frame)")
    keepScreenshot("yesterday opened at Lunch with Kathy", of: app)

    app.tabBars.buttons["Today"].tap()
    XCTAssertTrue(app.buttons[dayHeader(today)].waitForExistence(timeout: 30), "back on today")
  }

  /// A row whose line is on this page, tapped while a line under `Notes` holds the keyboard: the keyboard goes down and
  /// the list goes to the line, the page's last but one, which cannot come a third of the way down. The page is
  /// dragged within the space above the keyboard (a drag into it would put the keyboard away), and nothing is typed.
  @MainActor
  func test_a_row_on_this_page_jumps_to_its_line() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try open()
    try showTheEventsRows(in: app)
    let note = app.line("A note, 1")
    try drag(until: { self.onScreen(note, in: app, margin: 20) }, up: true, in: app)
    note.tapAtTheEnd()
    XCTAssertTrue(app.focusedLine.waitForExistence(timeout: 10), "the caret in his line under Notes")
    let keyboard = app.keyboards.firstMatch
    XCTAssertTrue(keyboard.waitForExistence(timeout: 10), "the keyboard up")
    let kids = cell(Self.eventsRows(today)[1], in: app)
    try drag(until: { kids.exists && kids.isHittable && self.onScreen(kids, in: app, margin: 10) }, up: false, in: app)
    XCTAssertTrue(keyboard.exists, "the keyboard still up")
    keepScreenshot("the keyboard up in Notes, Pick up the kids above it", of: app)

    kids.tap()
    XCTAssertTrue(keyboard.waitForNonExistence(timeout: 10), "the keyboard down")
    let line = app.textViews.matching(NSPredicate(format: "value BEGINSWITH %@", "Pick up the kids")).firstMatch
    XCTAssertTrue(line.waitForExistence(timeout: 10), "its line")
    XCTAssertTrue(waitUntilOnScreen(line, in: app), "its line on screen: \(line.frame)")
    keepScreenshot("Pick up the kids, near the page's end", of: app)
  }

  /// The day after tomorrow, its `Events` heading taken out by the seed: the rows are led by the quiet `Events` label, a
  /// header; its one row's line is on today's page, so it is a button. `Next day` is off on today: the calendar.
  @MainActor
  func test_the_label_row_on_a_page_without_an_events_heading() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try open()
    app.buttons[dayHeader(today)].tap()
    try calendarDay(today, adding: 2, in: app).tap()
    XCTAssertTrue(app.buttons[dayHeader(today, adding: 2)].waitForExistence(timeout: 30), "the day after tomorrow")

    let plumber = "All day, Call the plumber, \(Words.longLabel(today, adding: 0)) · Notes"
    XCTAssertTrue(cell(plumber, in: app).waitForExistence(timeout: 10), "its events row")
    XCTAssertEqual(try cellLabels(in: app, from: "Events", count: 2), ["Events", plumber], "the label, then the row")
    let label = cell("Events", in: app)
    XCTAssertTrue(try isHeader(label), "the label is a header")
    XCTAssertFalse(try isButton(label), "and no button")
    XCTAssertTrue(try isButton(cell(plumber, in: app)), "the row is a button")
    keepScreenshot("the label row on a page without an Events heading", of: app)
  }

  // MARK: Helpers

  @MainActor
  private func morningServer() throws -> SeededServer {
    SeededServer(base: try Wrapper.value("DAYTHREAD_MORNING_SERVER_URL"))
  }

  /// The app on the morning's server with today's strip drawn.
  @MainActor
  @discardableResult
  private func open(server: String? = nil, store: String = Wrapper.storeName()) throws -> XCUIApplication {
    let app = XCUIApplication.daythread(server: try server ?? morningServer().base, store: store)
    app.launch()
    XCTAssertTrue(app.buttons[dayHeader(try Wrapper.today())].waitForExistence(timeout: 30), "today's title")
    XCTAssertTrue(app.buttons[Self.eventsLine].waitForExistence(timeout: 30), "today's strip")
    return app
  }

  /// Today's events rows under its `Events` heading, as VoiceOver reads them: all-day first, then by the time.
  private static func eventsRows(_ today: Date) -> [String] {
    [
      "All day, Lunch with Kathy, \(Words.longLabel(today, adding: -1)) · Notes",
      "4:00 PM, Pick up the kids, in Notes",
      "5:30 PM, Flight to Lisbon, Trip notes",
      "7:00 PM, Book the table, in TODO",
    ]
  }

  /// The page's cell (a line or a guest row) that VoiceOver reads as `label`.
  @MainActor
  private func cell(_ label: String, in app: XCUIApplication) -> XCUIElement {
    app.cells.matching(NSPredicate(format: "label == %@", label)).firstMatch
  }

  /// A third of the way down the list's area under the navigation bar and above the tab bar (its bottom safe area):
  /// where a jump puts a row's top.
  @MainActor
  private static func thirdDown(in app: XCUIApplication) -> CGFloat {
    let top = app.navigationBars.firstMatch.frame.maxY
    let tabs = app.tabBars.firstMatch
    let bottom = tabs.exists ? tabs.frame.minY : app.windows.firstMatch.frame.maxY
    return top + (bottom - top) / 3
  }

  /// Whether the element is wholly in what the list shows: under the navigation bar, above the keyboard when it is up,
  /// else above the tab bar, `margin` points inside.
  @MainActor
  private func onScreen(_ element: XCUIElement, in app: XCUIApplication, margin: CGFloat = 0) -> Bool {
    guard element.exists else { return false }
    let top = app.navigationBars.firstMatch.frame.maxY
    let keyboard = app.keyboards.firstMatch
    let tabs = app.tabBars.firstMatch
    let bottom =
      keyboard.exists ? keyboard.frame.minY : tabs.exists ? tabs.frame.minY : app.windows.firstMatch.frame.maxY
    return element.frame.minY >= top + margin && element.frame.maxY <= bottom - margin
  }

  /// Waits up to `timeout` seconds for the element to be wholly in what the list shows (`onScreen`): a line can exist
  /// while the list still scrolls to it.
  @MainActor
  private func waitUntilOnScreen(_ element: XCUIElement, in app: XCUIApplication, timeout: TimeInterval = 15) -> Bool {
    let shown = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in self.onScreen(element, in: app) }, object: nil)
    return XCTWaiter.wait(for: [shown], timeout: timeout) == .completed
  }

  /// Drags the page by half of what the list shows, up (the content up) or down, until `done`; each drag starts and
  /// ends in that area, so with the keyboard up it never reaches into the keyboard (which would put it away).
  @MainActor
  private func drag(
    until done: () -> Bool, up: Bool, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
  ) throws {
    let window = app.windows.firstMatch
    for _ in 0..<12 {
      if done() { return }
      let top = app.navigationBars.firstMatch.frame.maxY + 20
      let keyboard = app.keyboards.firstMatch
      let tabs = app.tabBars.firstMatch
      let bottom = (keyboard.exists ? keyboard.frame.minY : tabs.exists ? tabs.frame.minY : window.frame.maxY) - 20
      let origin = window.coordinate(withNormalizedOffset: .zero)
      let (from, to) = up ? (bottom, top + (bottom - top) / 2) : (top, top + (bottom - top) / 2)
      origin.withOffset(CGVector(dx: window.frame.midX, dy: from))
        .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: window.frame.midX, dy: to)))
    }
    XCTAssertTrue(done(), "dragged twelve times, not there", file: file, line: line)
  }

  /// The events line tapped, and the first events row where it lands: the rows on screen.
  @MainActor
  private func showTheEventsRows(in app: XCUIApplication) throws {
    app.buttons[Self.eventsLine].tap()
    let last = cell(Self.eventsRows(try Wrapper.today())[3], in: app)
    let shown = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in self.onScreen(last, in: app) }, object: nil)
    XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: 15), .completed, "the events rows on screen")
  }

  /// The labels of the page's cells as the list orders them, `count` of them from the first labelled `first`.
  @MainActor
  private func cellLabels(in app: XCUIApplication, from first: String, count: Int) throws -> [String] {
    let list = try app.collectionViews.firstMatch.snapshot()
    let labels = list.children.filter { $0.elementType == .cell }.map(\.label)
    let start = try XCTUnwrap(labels.firstIndex(of: first), "no cell \(first) in \(labels)")
    XCTAssertGreaterThanOrEqual(labels.count - start, count, "fewer than \(count) cells from \(first) in \(labels)")
    return Array(labels[start..<min(labels.count, start + count)])
  }

  /// Whether VoiceOver reads the element as a button. UI automation lists a list cell with the button trait as a cell
  /// still, and has no public reading of its traits: the snapshot's own `traits` is read, and its absence fails.
  @MainActor
  private func isButton(_ element: XCUIElement) throws -> Bool {
    try traits(of: element).contains(.button)
  }

  /// Whether VoiceOver reads the element as a header.
  @MainActor
  private func isHeader(_ element: XCUIElement) throws -> Bool {
    try traits(of: element).contains(.header)
  }

  @MainActor
  private func traits(of element: XCUIElement) throws -> UIAccessibilityTraits {
    let snapshot = try element.snapshot() as AnyObject
    let key = "traits"
    let value = snapshot.responds(to: NSSelectorFromString(key)) ? snapshot.value(forKey: key) as? NSNumber : nil
    return UIAccessibilityTraits(rawValue: try XCTUnwrap(value, "this XCTest's snapshot has no traits to read").uint64Value)
  }

  /// The day `days` after `today` in the open calendar, the month turned forward to it when needed.
  @MainActor
  private func calendarDay(_ today: Date, adding days: Int, in app: XCUIApplication) throws -> XCUIElement {
    // The calendar's own label for a day: "Tuesday, December 1" (with "Today, " before the system's today).
    let day = app.buttons.matching(
      NSPredicate(format: "label ENDSWITH %@", ", \(Words.calendarLabel(today, adding: days))")
    ).firstMatch
    let next = app.buttons["Next Month"]
    XCTAssertTrue(next.waitForExistence(timeout: 10), "the calendar")
    for _ in 0..<2 where !day.waitForExistence(timeout: 2) {
      next.tap()
    }
    XCTAssertTrue(day.exists, "the day in the calendar")
    return day
  }

  /// The app ended in a synchronous teardown block of its own: an async one on the main actor never runs after a
  /// failure that stopped the test, and the run then hangs in `Tear Down` (`DraftUITests`).
  private func endTheAppFirstWhenDone() {
    addTeardownBlock { XCUIApplication().terminate() }
  }

  /// How many asks for a day draft (`POST /api/v1/day-draft`) the counting proxy at `base` has passed on.
  private static func asks(through base: String) async throws -> Int {
    let url = try XCTUnwrap(URL(string: "\(base)/proxy/count?path=/api/v1/day-draft"))
    let (data, _) = try await URLSession.shared.data(from: url)
    return try XCTUnwrap(Int(String(decoding: data, as: UTF8.self)), "the proxy's count")
  }

  /// Waits up to `timeout` seconds for the proxy at `base` to have passed on `count` asks.
  private static func waitForAsks(
    _ count: Int, through base: String, timeout: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line
  ) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    var last = 0
    repeat {
      last = try await Self.asks(through: base)
      if last >= count { return }
      try await Task.sleep(nanoseconds: 200_000_000)
    } while Date() < deadline
    XCTFail("the proxy passed on \(last) asks, not \(count)", file: file, line: line)
  }

  /// When the test ends, sets the to-do with these words aside again if it is not, so the next test meets the seed.
  private func putAsideWhenDone(_ title: String, on server: SeededServer) {
    addTeardownBlock {
      try await server.setAside(title, today: Words.iso(try Wrapper.today()))
    }
  }

  /// Every `Bring back` button on screen. Each is read as `Bring back <words>`, so that VoiceOver can tell the rows'
  /// buttons apart; its title on screen is `Bring back`.
  @MainActor
  private func bringBacks(in app: XCUIApplication) -> XCUIElementQuery {
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Bring back "))
  }

  /// The `Bring back` button of the `Not today` row with these words: the one that names them, under its words.
  @MainActor
  private func bringBack(_ title: String, in app: XCUIApplication) throws -> XCUIElement {
    let row = app.element("\(title), Unscheduled")
    XCTAssertTrue(row.waitForExistence(timeout: 10), "the Not today row \(title)")
    let button = app.buttons["Bring back \(title)"]
    XCTAssertTrue(button.exists, "the row's Bring back")
    XCTAssertGreaterThanOrEqual(button.frame.minY, row.frame.maxY - 1, "Bring back is under its row's words")
    return button
  }

  /// The screen as it is now, kept in the test's results under `name` (the evidence of `tests/evidence/`).
  @MainActor
  private func keepScreenshot(_ name: String, of app: XCUIApplication) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}

extension SeededServer {
  /// The titles of the to-dos today's stored draft lists under `N more open` that are still offered, as the app reads
  /// them (`DraftView.moreOpen`): open, not set aside, with no row on today's page and planned for no later day.
  fileprivate func offeredMoreOpen(today: Date) async throws -> [String] {
    let todayPage = "day:\(Words.iso(today))"
    let draftText = try await document(of: "draft:\(todayPage)")
    let draft = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(draftText.utf8)) as? [String: Any])
    let ids = draft["moreOpen"] as? [String] ?? []
    let pageText = try await document(of: todayPage)
    let page = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(pageText.utf8)) as? [[String: Any]])
    func rowIds(_ blocks: [[String: Any]]) -> [String] {
      blocks.flatMap { block -> [String] in
        let own = block["type"] as? String == "task" ? [(block["props"] as? [String: Any])?["taskId"] as? String] : []
        return own.compactMap { $0 } + rowIds(block["children"] as? [[String: Any]] ?? [])
      }
    }
    let onPage = Set(rowIds(page))
    let workspace = try await workspace().workspace
    let tasks = try XCTUnwrap(workspace["tasks"] as? [[String: Any]])
    var offered: [String] = []
    for id in ids where !onPage.contains(id) {
      guard let task = tasks.first(where: { $0["id"] as? String == id }), let title = task["title"] as? String,
        (task["status"] as? String ?? "open") == "open", task["paused"] as? Bool != true
      else { continue }
      if let planned = try await plannedDay(of: title), planned > Words.iso(today) { continue }
      offered.append(title)
    }
    return offered
  }
}

extension XCUIApplication {
  /// The strip's row that VoiceOver reads as `label`, one element of its words and its tag. A row of the page reads
  /// the same words (`Pay the gas bill, Due today` on yesterday's page) but is a cell, never matched here.
  fileprivate func element(_ label: String) -> XCUIElement {
    otherElements.matching(NSPredicate(format: "label == %@", label)).firstMatch
  }
}
