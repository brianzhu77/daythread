import Synchronization
import XCTest

/// The Calendar tab (`native-phase-1.md` §16, slice 1e.2) by real touches, on its own seeded server (`native/scripts/
/// ui-test.sh`, port 3748): the ten days with their cards, rows and tags, `Earlier`, `Later` and `Today`, a header and a
/// card opening their day, a later day's prompt with `Cancel` and `Create page`, the day screen's later day reached by
/// the title's calendar, the tab tapped again, and the screen as it looks. Only `Create page` writes; its test has the
/// server put the page it made in Trash when it ends and waits for that, so every test meets the seed as it was. Today
/// is the server's, read from the wrapper.
final class CalendarUITests: XCTestCase {
  /// The first test whose restore could not put the seed back, and why: every later test of the class stops in
  /// `setUp`, naming it. Set once. Also written to the seeded server (`SeededServer.markSeedChanged`): the test runner
  /// is restarted after a failure in an async test, which forgets this.
  private static let seedChangedBy = Mutex<String?>(nil)

  override func setUp() async throws {
    continueAfterFailure = false
    if let first = Self.seedChangedBy.withLock({ $0 }) { throw SeedChanged(first: first) }
    if let first = try await calendarServer().seedChangedMark(page: "calendar-seed-changed") {
      throw SeedChanged(first: first)
    }
  }

  // MARK: What shows

  @MainActor
  func test_the_ten_days_show() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try openCalendar()
    XCTAssertTrue(app.navigationBars["Calendar"].exists, "the large title")
    XCTAssertTrue(element(header(today, adding: 0), in: app).exists, "today's header")
    XCTAssertTrue(element("Today, Wrote the plan · Called Lu", in: app).exists, "today's card, two lines")
    XCTAssertTrue(element("Pack the bag", in: app).exists, "today's row, no tag")

    XCTAssertTrue(reveal(element(header(today, adding: 1), in: app), in: app), "tomorrow's header")
    XCTAssertTrue(element("Tomorrow, Book the flights · Renew the passport", in: app).exists, "tomorrow's card")
    for label in [
      "Book the flights", "Renew the passport, Was due \(Words.weekday(today, adding: -1))", "Pay the rent, Due tomorrow",
    ] {
      XCTAssertTrue(reveal(element(label, in: app), in: app), "tomorrow's row \(label)")
    }
    XCTAssertTrue(reveal(element(header(today, adding: 2), in: app), in: app), "the day after, quiet, alone")
    XCTAssertTrue(
      reveal(element("Water the ferns, Due \(Words.weekday(today, adding: 3))", in: app), in: app),
      "three days on: its row")
    XCTAssertFalse(
      cardOf(today, adding: 3, in: app).exists, "no card on a later day without a page")

    try scrollToTheTop(app)
    let earlier = control("Earlier", in: app)
    let later = control("Later", in: app)
    let todayControl = control("Today", in: app)
    XCTAssertTrue(earlier.isHittable, "Earlier")
    XCTAssertTrue(later.isHittable, "Later")
    XCTAssertTrue(waitUntilNotDrawn(todayControl), "Today not drawn on today's ten")
    app.terminate()
  }

  /// `Later`: the ten from ten days on, `Today` drawn; `Today`: today's ten; `Earlier`: the ten before, yesterday's
  /// card and both history sentences. The controls change with the days applied, so each step waits for a header.
  @MainActor
  func test_earlier_later_and_today() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try openCalendar()

    control("Later", in: app).tap()
    XCTAssertTrue(waitForFirstHeader(header(today, adding: 10), in: app), "ten days on, first")
    XCTAssertTrue(waitUntilHittable(control("Today", in: app)), "Today drawn")

    control("Today", in: app).tap()
    XCTAssertTrue(waitForFirstHeader(header(today, adding: 0), in: app), "today's ten again")
    XCTAssertTrue(waitUntilNotDrawn(control("Today", in: app)), "Today not drawn on today's ten")

    control("Earlier", in: app).tap()
    XCTAssertTrue(waitForFirstHeader(header(today, adding: -10), in: app), "ten days back, first")
    XCTAssertTrue(
      element("No page for this day · task history not shown yet.", in: app).exists, "a past day with no page")
    XCTAssertTrue(reveal(element("Yesterday, Read the news", in: app), in: app), "yesterday's card")
    XCTAssertTrue(reveal(element("Task history not shown yet.", in: app), in: app), "a past day with a page")
    XCTAssertFalse(element(header(today, adding: 0), in: app).exists, "today is not among them")
    app.terminate()
  }

  @MainActor
  func test_a_header_and_a_card_open_their_day() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try openCalendar()

    element(header(today, adding: 1), in: app).tap()
    XCTAssertTrue(waitUntilSelected(app.tabBars.buttons["Today"]), "the Today tab")
    XCTAssertTrue(app.buttons[dayHeader(today, adding: 1)].waitForExistence(timeout: 30), "tomorrow on the day screen")

    app.tabBars.buttons["Calendar"].tap()
    XCTAssertTrue(waitForFirstHeader(header(today, adding: 0), in: app), "back on the Calendar, today's ten")
    element("Today, Wrote the plan · Called Lu", in: app).tap()
    XCTAssertTrue(waitUntilSelected(app.tabBars.buttons["Today"]), "the Today tab")
    XCTAssertTrue(app.buttons[dayHeader(today)].waitForExistence(timeout: 30), "today on the day screen")

    // The seed has no page from ten days on, so no header there opens a day: the tab is left by the tab bar instead.
    // A first day other than today proves the tab is as he left it (D30, D31); a reset would give today's.
    app.tabBars.buttons["Calendar"].tap()
    XCTAssertTrue(waitUntilSelected(app.tabBars.buttons["Calendar"]), "the Calendar tab")
    control("Later", in: app).tap()
    XCTAssertTrue(waitForFirstHeader(header(today, adding: 10), in: app), "ten days on, first")
    app.tabBars.buttons["Today"].tap()
    XCTAssertTrue(waitUntilSelected(app.tabBars.buttons["Today"]), "the Today tab again")
    app.tabBars.buttons["Calendar"].tap()
    XCTAssertTrue(waitForFirstHeader(header(today, adding: 10), in: app), "the Calendar kept its first day")
    app.terminate()
  }

  // MARK: A later day without a page

  @MainActor
  func test_a_later_days_prompt_and_cancel() async throws {
    let today = try Wrapper.today()
    let server = try calendarServer()
    endTheAppFirstWhenDone()
    let app = try openCalendar()
    let threeOn = element(header(today, adding: 3), in: app)
    XCTAssertTrue(reveal(threeOn, in: app), "three days on")
    threeOn.tap()

    let alert = app.alerts.firstMatch
    XCTAssertTrue(alert.waitForExistence(timeout: 10), "the prompt")
    XCTAssertTrue(alert.staticTexts[Self.notYet(today, adding: 3)].exists, "its title: \(alert.debugDescription)")
    XCTAssertTrue(alert.buttons["Cancel"].exists)
    XCTAssertTrue(alert.buttons["Create page"].exists)
    alert.buttons["Cancel"].tap()
    XCTAssertTrue(alert.waitForNonExistence(timeout: 10), "no prompt")
    XCTAssertTrue(app.tabBars.buttons["Calendar"].isSelected, "still on the Calendar")
    let pages = try await server.dayPages(on: Words.iso(today, adding: 3))
    XCTAssertEqual(pages, [], "no page made")
    app.terminate()
  }

  /// `Create page` opens the day on the Today tab and the day screen makes its page; the server holds it live, then
  /// the restore puts it in Trash (`delete-page`), so the day is again without a live page. A page `day:<date>:2` (or
  /// later) from an earlier run is accepted.
  @MainActor
  func test_create_page_makes_the_page() async throws {
    let today = try Wrapper.today()
    let server = try calendarServer()
    let day = Words.iso(today, adding: 5)
    restoreWhenDone("the page of \(day)") {
      for page in try await server.dayPages(on: day) where page.live {
        try await server.require([
          "type": "delete-page", "pageId": page.id, "at": ISO8601DateFormatter().string(from: Date()),
        ])
      }
      try await server.requireSoon("no live page of \(day)") {
        try await server.dayPages(on: day).allSatisfy { !$0.live }
      }
    }
    let app = try openCalendar()
    let fiveOn = element(header(today, adding: 5), in: app)
    XCTAssertTrue(reveal(fiveOn, in: app), "five days on")
    fiveOn.tap()
    let alert = app.alerts.firstMatch
    XCTAssertTrue(alert.waitForExistence(timeout: 10), "the prompt")
    alert.buttons["Create page"].tap()

    XCTAssertTrue(waitUntilSelected(app.tabBars.buttons["Today"]), "the Today tab")
    XCTAssertTrue(app.buttons[dayHeader(today, adding: 5)].waitForExistence(timeout: 30), "the day on the day screen")
    try await server.requireSoon("a live page of \(day)", timeout: 30) {
      try await server.dayPages(on: day).contains { $0.live && $0.id.hasPrefix("day:\(day)") }
    }
    let sentence = app.staticTexts[Self.notYet(today, adding: 5)]
    XCTAssertTrue(sentence.waitForNonExistence(timeout: 30), "the page drawn in place of the prompt")
    app.terminate()
  }

  /// The day screen's later day (§16.8, D33), reached by the title's calendar: the prompt in the header, `Planned or due
  /// this day` with its row, then the events rows under `Events`; the row tapped opens today at its line.
  @MainActor
  func test_the_later_days_screen() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try openLaterDay(today, adding: 3)

    XCTAssertTrue(app.staticTexts[Self.notYet(today, adding: 3)].waitForExistence(timeout: 10), "the sentence")
    XCTAssertTrue(app.buttons["Create page"].exists)
    // The strip's GroupBox label is drawn in capitals; VoiceOver is handed the words as written.
    let planned = app.descendants(matching: .any)
      .matching(NSPredicate(format: "label ==[c] %@", "Planned or due this day")).firstMatch
    XCTAssertTrue(planned.waitForExistence(timeout: 10), "the strip's part")
    let ferns = app.descendants(matching: .any)
      .matching(NSPredicate(format: "label == %@", "Water the ferns, Due \(Words.weekday(today, adding: 3))")).firstMatch
    XCTAssertTrue(ferns.exists, "its row with its tag")
    XCTAssertGreaterThanOrEqual(planned.frame.minY, app.buttons["Create page"].frame.maxY - 0.5, "under the prompt")

    let dentist = "10:00 AM, Dentist, \(Words.longLabel(today, adding: 0)) · Notes"
    let label = cell("Events", in: app)
    let row = cell(dentist, in: app)
    XCTAssertTrue(label.waitForExistence(timeout: 10), "the Events label")
    XCTAssertTrue(row.waitForExistence(timeout: 10), "the events row")
    XCTAssertGreaterThanOrEqual(row.frame.minY, label.frame.maxY - 0.5, "the row under its label")
    XCTAssertGreaterThanOrEqual(label.frame.minY, ferns.frame.maxY - 0.5, "the events after the strip")

    row.tap()
    XCTAssertTrue(app.buttons[dayHeader(today)].waitForExistence(timeout: 30), "today")
    let line = app.textViews.matching(NSPredicate(format: "value BEGINSWITH %@", "Dentist")).firstMatch
    XCTAssertTrue(line.waitForExistence(timeout: 10), "its line")
    XCTAssertTrue(waitUntilOnScreen(line, in: app), "its line on screen: \(line.frame)")
    app.terminate()
  }

  // MARK: The tab

  /// The Calendar tab tapped again (§16.3, D31): from ten days on, scrolled, the list goes to its very top with the
  /// title expanded, still ten days on; tapped at that top, today's ten. At an accessibility text size (the app's
  /// launch argument), where the ten quiet days are taller than the screen; at the default size they fit and nothing
  /// scrolls.
  @MainActor
  func test_the_tab_tapped_again_goes_to_the_top_then_today() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try openCalendar(arguments: [
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM",
    ])
    let calendarTab = app.tabBars.buttons["Calendar"]
    XCTAssertTrue(waitForBar(app) { $0 > 90 }, "the large title shows at first")
    let expanded = app.navigationBars.firstMatch.frame.height
    control("Later", in: app).tap()
    XCTAssertTrue(waitForFirstHeader(header(today, adding: 10), in: app), "ten days on")
    let list = app.collectionViews.firstMatch
    list.swipeUp()
    list.swipeUp()
    XCTAssertTrue(waitForBar(app) { $0 < expanded - 20 }, "scrolled, the title collapses into the bar")

    calendarTab.tap()
    XCTAssertTrue(waitForBar(app) { abs($0 - expanded) < 1 }, "at the very top, the title expanded again")
    let measured = XCTAttachment(
      string: "the bar: \(expanded) expanded, \(app.navigationBars.firstMatch.frame.height) after the tap")
    measured.name = "bar heights"
    measured.lifetime = .keepAlways
    add(measured)
    XCTAssertTrue(element(header(today, adding: 10), in: app).exists, "still ten days on")

    calendarTab.tap()
    XCTAssertTrue(waitForFirstHeader(header(today, adding: 0), in: app), "at the top, today's ten")
    app.terminate()
  }

  // MARK: How it looks

  /// The evidence of `tests/evidence/native-phase-1e2/`, of the device's screen: light, from today, after `Earlier`,
  /// the prompt, the later day's screen; dark, from today; the largest text size (the app's launch argument), light,
  /// from today, the controls in a column, a tag under its words; landscape, or a note that the simulator did not turn
  /// the app. The appearance and the orientation are put back in a synchronous teardown block of their own.
  @MainActor
  func test_the_calendar_as_it_looks() throws {
    let today = try Wrapper.today()
    let appearance = XCUIDevice.shared.appearance
    addTeardownBlock {
      XCUIDevice.shared.appearance = appearance
      XCUIDevice.shared.orientation = .portrait
    }
    endTheAppFirstWhenDone()
    XCUIDevice.shared.appearance = .light
    let app = try openCalendar()
    keepScreenshot("calendar")
    control("Earlier", in: app).tap()
    XCTAssertTrue(waitForFirstHeader(header(today, adding: -10), in: app))
    XCTAssertTrue(reveal(element("Task history not shown yet.", in: app), in: app))
    keepScreenshot("calendar, earlier")
    try scrollToTheTop(app)
    control("Today", in: app).tap()
    XCTAssertTrue(waitForFirstHeader(header(today, adding: 0), in: app))
    let threeOn = element(header(today, adding: 3), in: app)
    XCTAssertTrue(reveal(threeOn, in: app))
    threeOn.tap()
    let alert = app.alerts.firstMatch
    XCTAssertTrue(alert.waitForExistence(timeout: 10), "the prompt")
    XCTAssertTrue(waitUntilHittable(alert.buttons["Create page"]))
    keepScreenshot("prompt")
    alert.buttons["Cancel"].tap()
    XCTAssertTrue(alert.waitForNonExistence(timeout: 10))
    app.terminate()

    let later = try openLaterDay(today, adding: 3)
    XCTAssertTrue(cell("Events", in: later).waitForExistence(timeout: 10))
    keepScreenshot("later day")
    later.terminate()

    XCUIDevice.shared.appearance = .dark
    let dark = try openCalendar()
    keepScreenshot("calendar, dark")
    dark.terminate()
    XCUIDevice.shared.appearance = .light

    let largest = try openCalendar(arguments: [
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ])
    keepScreenshot("calendar, largest text")
    control("Later", in: largest).tap()
    XCTAssertTrue(waitForFirstHeader(header(today, adding: 10), in: largest))
    let earlier = control("Earlier", in: largest)
    let laterControl = control("Later", in: largest)
    let todayControl = control("Today", in: largest)
    XCTAssertTrue(waitUntilHittable(todayControl))
    XCTAssertGreaterThanOrEqual(laterControl.frame.minY, earlier.frame.maxY - 0.5, "Later under Earlier")
    XCTAssertGreaterThanOrEqual(todayControl.frame.minY, laterControl.frame.maxY - 0.5, "Today under Later")
    XCTAssertLessThan(abs(todayControl.frame.minX - earlier.frame.minX), 1, "at the leading edge")
    keepScreenshot("controls in a column, largest text")
    todayControl.tap()
    XCTAssertTrue(waitForFirstHeader(header(today, adding: 0), in: largest))
    XCTAssertTrue(reveal(element("Pay the rent, Due tomorrow", in: largest), in: largest))
    keepScreenshot("tags under their words, largest text")
    largest.terminate()

    let turnedApp = try openCalendar()
    let upright = turnedApp.windows.firstMatch.frame.width
    XCUIDevice.shared.orientation = .landscapeLeft
    let turned = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in turnedApp.windows.firstMatch.frame.width > upright }, object: nil)
    if XCTWaiter.wait(for: [turned], timeout: 15) == .completed {
      keepScreenshot("calendar, landscape")
    } else {
      let note = XCTAttachment(
        string: "The simulator did not turn the app to landscape (its window is \(upright) wide upright and after).")
      note.name = "landscape not seen"
      note.lifetime = .keepAlways
      add(note)
    }
    turnedApp.terminate()
  }

  // MARK: Helpers

  private func calendarServer() throws -> SeededServer {
    SeededServer(base: try Wrapper.value("DAYTHREAD_CALENDAR_SERVER_URL"))
  }

  /// The app on the Calendar's server, a store of its own, on the Calendar tab with today's header on screen.
  @MainActor
  private func openCalendar(arguments: [String] = []) throws -> XCUIApplication {
    let today = try Wrapper.today()
    let app = XCUIApplication.daythread(server: try calendarServer().base, store: Wrapper.storeName())
    app.launchArguments += arguments
    app.launch()
    let tab = app.tabBars.buttons["Calendar"]
    XCTAssertTrue(tab.waitForExistence(timeout: 30))
    tab.tap()
    XCTAssertTrue(waitUntilHittable(element(header(today, adding: 0), in: app), timeout: 30), "today's header")
    return app
  }

  /// The app on the Calendar's server, its Today tab moved by the title's calendar to the day `days` on.
  @MainActor
  private func openLaterDay(_ today: Date, adding days: Int) throws -> XCUIApplication {
    let app = XCUIApplication.daythread(server: try calendarServer().base, store: Wrapper.storeName())
    app.launch()
    let title = app.buttons[dayHeader(today)]
    XCTAssertTrue(title.waitForExistence(timeout: 30), "today's title")
    title.tap()
    let day = app.buttons.matching(
      NSPredicate(format: "label ENDSWITH %@", ", \(Words.calendarLabel(today, adding: days))")
    ).firstMatch
    let next = app.buttons["Next Month"]
    XCTAssertTrue(next.waitForExistence(timeout: 10), "the calendar")
    for _ in 0..<2 where !day.waitForExistence(timeout: 2) { next.tap() }
    day.tap()
    XCTAssertTrue(app.buttons[dayHeader(today, adding: days)].waitForExistence(timeout: 30), "the later day")
    return app
  }

  /// A day's header as VoiceOver reads it: `Dec 6, Today, Sunday` (the relative word only for the three days that
  /// have one).
  private func header(_ today: Date, adding days: Int) -> String {
    let relative = [-1: "Yesterday", 0: "Today", 1: "Tomorrow"][days]
    return [Words.calendarMonthDay(today, adding: days), relative, Words.fullWeekday(today, adding: days)]
      .compactMap { $0 }.joined(separator: ", ")
  }

  /// The day screen's sentence for a later day, as `DayTitle.text` words it in English: `Wednesday, Dec 9 hasn't
  /// happened yet`.
  private static func notYet(_ today: Date, adding days: Int) -> String {
    "\(Words.fullWeekday(today, adding: days)), \(Words.calendarMonthDay(today, adding: days)) hasn't happened yet"
  }

  /// The element of the Calendar list that VoiceOver reads as `label`.
  @MainActor
  private func element(_ label: String, in app: XCUIApplication) -> XCUIElement {
    app.collectionViews.firstMatch.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label))
      .firstMatch
  }

  /// A card of the day `days` on: its title is the short weekday there.
  @MainActor
  private func cardOf(_ today: Date, adding days: Int, in app: XCUIApplication) -> XCUIElement {
    app.collectionViews.firstMatch.descendants(matching: .any)
      .matching(NSPredicate(format: "label BEGINSWITH %@", "\(Words.weekday(today, adding: days)), ")).firstMatch
  }

  /// One of the three controls, inside the list: the tab bar's `Today` has the same name and is always hittable.
  @MainActor
  private func control(_ title: String, in app: XCUIApplication) -> XCUIElement {
    app.collectionViews.firstMatch.buttons[title]
  }

  /// The day screen's cell that VoiceOver reads as `label`.
  @MainActor
  private func cell(_ label: String, in app: XCUIApplication) -> XCUIElement {
    app.cells.matching(NSPredicate(format: "label == %@", label)).firstMatch
  }

  /// Waits for `label`'s header to be on screen with no header above it: the first day shown.
  @MainActor
  private func waitForFirstHeader(_ label: String, in app: XCUIApplication, timeout: TimeInterval = 15) -> Bool {
    let first = element(label, in: app)
    let headers = app.collectionViews.firstMatch.cells
    let check = NSPredicate { _, _ in
      guard first.exists, first.isHittable else { return false }
      let above = headers.allElementsBoundByIndex.filter {
        $0.frame.maxY <= first.frame.minY + 0.5 && $0.label.contains(", ") && $0.label != label
      }
      return above.isEmpty
    }
    return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: check, object: nil)], timeout: timeout) == .completed
  }

  /// Drags the list up, a third of what it shows at a time, until the element is wholly between the bar and the tab
  /// bar; true once it is.
  @MainActor
  private func reveal(_ target: XCUIElement, in app: XCUIApplication) -> Bool {
    // Read at once after each drag (which waits for the app to be idle): a predicate expectation bounded at a second
    // is not evaluated again within it.
    for _ in 0..<12 {
      if onScreen(target, in: app) { return true }
      let list = app.collectionViews.firstMatch
      let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
      start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -list.frame.height / 3)))
    }
    return onScreen(target, in: app)
  }

  /// Back to the list's top, by drags down.
  @MainActor
  private func scrollToTheTop(_ app: XCUIApplication) throws {
    let earlier = control("Earlier", in: app)
    for _ in 0..<12 where !onScreen(earlier, in: app) {
      app.collectionViews.firstMatch.swipeDown()
    }
    XCTAssertTrue(onScreen(earlier, in: app), "the list's top")
  }

  /// Whether the element is wholly under the navigation bar and above the tab bar.
  @MainActor
  private func onScreen(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
    guard element.exists else { return false }
    let top = app.navigationBars.firstMatch.frame.maxY
    let tabs = app.tabBars.firstMatch
    let bottom = tabs.exists ? tabs.frame.minY : app.windows.firstMatch.frame.maxY
    return element.frame.minY >= top - 0.5 && element.frame.maxY <= bottom + 0.5
  }

  @MainActor
  private func waitUntilOnScreen(_ element: XCUIElement, in app: XCUIApplication, timeout: TimeInterval = 15) -> Bool {
    let shown = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in self.onScreen(element, in: app) }, object: nil)
    return XCTWaiter.wait(for: [shown], timeout: timeout) == .completed
  }

  @MainActor
  private func waitUntilHittable(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
    let hittable = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in element.exists && element.isHittable }, object: nil)
    return XCTWaiter.wait(for: [hittable], timeout: timeout) == .completed
  }

  /// `Today` while today's ten are shown: hidden from VoiceOver and from touch (the web's `invisible`), so UI
  /// automation finds no hittable button of that name in the list.
  @MainActor
  private func waitUntilNotDrawn(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
    let gone = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in !(element.exists && element.isHittable) }, object: nil)
    return XCTWaiter.wait(for: [gone], timeout: timeout) == .completed
  }

  @MainActor
  private func waitUntilSelected(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
    let selected = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in element.exists && element.isSelected }, object: nil)
    return XCTWaiter.wait(for: [selected], timeout: timeout) == .completed
  }

  /// Waits up to `timeout` seconds for the navigation bar's height to satisfy `holds`.
  @MainActor
  private func waitForBar(_ app: XCUIApplication, timeout: TimeInterval = 10, _ holds: @escaping (CGFloat) -> Bool)
    -> Bool
  {
    let bar = app.navigationBars.firstMatch
    let check = NSPredicate { _, _ in bar.exists && holds(bar.frame.height) }
    return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: check, object: nil)], timeout: timeout) == .completed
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
    let server = try? calendarServer()
    addTeardownBlock {
      do {
        try await restore()
      } catch {
        let said = "\(testName) could not put \(what) back (\(error))"
        Self.seedChangedBy.withLock { if $0 == nil { $0 = said } }
        // Once more if the first try fails: a server blip would let the class run on a changed seed after a restart.
        var marked = (try? await server?.markSeedChanged(said, page: "calendar-seed-changed")) != nil
        if !marked { marked = (try? await server?.markSeedChanged(said, page: "calendar-seed-changed")) != nil }
        XCTFail("\(said); the seed is changed for the rest of this run\(marked ? "" : " (the server was not told)")")
      }
    }
    endTheAppFirstWhenDone()
  }

  /// The screen as it is now, kept in the test's results under `name` (the evidence of `tests/evidence/`): the
  /// device's screen, so the alert is in it.
  @MainActor
  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}

extension SeededServer {
  /// A day page as the server holds it: its id, and whether it is live (no trash stamp).
  fileprivate struct DayPage: Equatable, Sendable {
    let id: String
    let live: Bool
  }

  /// Every day page of `day` on the server now, in Trash or not.
  fileprivate func dayPages(on day: String) async throws -> [DayPage] {
    let pages = try await workspace().workspace["pages"] as? [[String: Any]] ?? []
    return pages.compactMap { page in
      guard page["type"] as? String == "daily", page["date"] as? String == day, let id = page["id"] as? String else {
        return nil
      }
      let stamp = page["trashedAt"]
      return DayPage(id: id, live: stamp == nil || stamp is NSNull || (stamp as? String) == "")
    }
  }
}
