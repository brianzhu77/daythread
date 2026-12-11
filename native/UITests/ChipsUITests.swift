import XCTest

/// A date chip's pill by a real touch, on the chips server (`native/scripts/ui-test.sh`, port 3751): a tap on it opens
/// its day, the keyboard put away, though the caret was in another line (Review Focus 1); a long press on it lifts its
/// row, as one on its words does (fix 1: the pill starts no drag of its own); VoiceOver reads each chip as its pill's
/// words; and, on request, the pills as they look (`TEST_RUNNER_DAYTHREAD_CHIPS_LOOKS=1`).
///
/// Each test reads today's page as the seed wrote it in `setUp` and has it put back when it ends (`ChipsSeed.swift`); a
/// restore that does not land stops the class. Only `testPressingAPillMovesItsLine` moves anything (and moves it back);
/// no test reads the lines' order but its own, and each launches with a store of its own, so they run in any order.
final class ChipsUITests: XCTestCase, ChipsSeedTests, LinesSeedTests {
  override func setUp() async throws {
    continueAfterFailure = false
    try await stopIfTheChipsSeedChanged()
    restoreTheChipsSeedWhenDone(try await chipsSeedDocument())
  }

  /// The line whose words (as VoiceOver reads them: a chip as its label) end with `ending`.
  private func line(endingWith ending: String, in app: XCUIApplication) -> XCUIElement {
    app.textViews.matching(NSPredicate(format: "value ENDSWITH %@", ending)).firstMatch
  }

  @MainActor
  func testTappingAChipOpensItsDay() throws {
    let today = try Wrapper.today()
    let app = XCUIApplication.daythread(server: try chipsServer().base, store: Wrapper.storeName())
    addTeardownBlock { app.terminate() }
    app.launch()
    let todaysTitle = app.buttons[dayHeader(today)]
    let tomorrowsTitle = app.buttons[dayHeader(today, adding: 1)]
    XCTAssertTrue(todaysTitle.waitForExistence(timeout: 30), "today's title")
    XCTAssertFalse(tomorrowsTitle.exists, "tomorrow is not shown before the tap")

    // The caret in another line, the keyboard up.
    let review = line(endingWith: " Review the notes", in: app)
    bringOnScreen(review, in: app)
    review.tapAtTheEnd()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard is up")

    // `Call Sam`'s line starts with its pill (`Tomorrow · 3 PM`).
    let call = line(endingWith: " Call Sam", in: app)
    bringOnScreen(call, in: app)
    pillPoint(of: call).tap()

    XCTAssertTrue(tomorrowsTitle.waitForExistence(timeout: 10), "tomorrow's title")
    XCTAssertFalse(todaysTitle.exists, "today's title is gone")
    // The keyboard slides down: waited for, bounded.
    let down = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.keyboards.firstMatch)
    _ = XCTWaiter.wait(for: [down], timeout: 5)
    XCTAssertEqual(app.keyboards.count, 0, "the keyboard is put away")
  }

  /// A long press on `Call Sam`'s pill, the caret in no line (fix 1), lifts its row: dropped below
  /// `Review the notes` it stands there; moved back the same way, it stands first again.
  @MainActor
  func testPressingAPillMovesItsLine() throws {
    let app = XCUIApplication.daythread(server: try chipsServer().base, store: Wrapper.storeName())
    app.launch()
    XCTAssertTrue(app.buttons[dayHeader(try Wrapper.today())].waitForExistence(timeout: 30), "today's title")
    let call = line(endingWith: " Call Sam", in: app)
    let review = line(endingWith: " Review the notes", in: app)
    bringOnScreen(review, in: app)
    bringOnScreen(call, in: app)
    XCTAssertTrue(callStandsFirst(call, review), "Call Sam stands before Review the notes, as seeded")

    // No caret, so no keyboard: a keyboard going down as the row lifts moves the list under a drag already aimed.
    XCTAssertEqual(app.keyboards.count, 0, "no keyboard")
    movePill(of: call, onto: review, at: 0.9, in: app)
    XCTAssertTrue(soon { !self.callStandsFirst(call, review) }, "Call Sam stands after Review the notes")

    XCTAssertEqual(app.keyboards.count, 0, "no keyboard after the drop")
    movePill(of: call, onto: review, at: 0.1, in: app)
    XCTAssertTrue(soon { self.callStandsFirst(call, review) }, "Call Sam stands first again")
  }

  /// VoiceOver reads each chip as its pill's words (Correction 5), in a line's value and in a to-do's circle, the words
  /// computed from the seed's today, never the device's clock. Moves nothing and types nothing.
  @MainActor
  func testTheChipsReadAsTheirLabels() throws {
    let today = try Wrapper.today()
    let app = XCUIApplication.daythread(server: try chipsServer().base, store: Wrapper.storeName())
    addTeardownBlock { app.terminate() }
    app.launch()
    XCTAssertTrue(app.buttons[dayHeader(today)].waitForExistence(timeout: 30), "today's title")

    // `chipLabel` adds the year off the page's year, as `nextDayLabel` does: yesterday on January 1 carries it.
    let yesterday = Words.nextDayLabel(today, adding: -1)
    for words in ["Tomorrow · 3 PM Call Sam", "\(yesterday) Review the notes", "Standup Today · 9:30 AM"] {
      let read = app.line(words)
      XCTAssertTrue(tryToBringOnScreen(read, in: app), "a line reads \"\(words)\"")
    }
    let plumbersCircle = app.circle("Tomorrow · 3 PM Call the plumber")
    XCTAssertTrue(
      tryToBringOnScreen(plumbersCircle, in: app), "the to-do's circle reads \"Complete Tomorrow · 3 PM Call the plumber\"")
  }

  /// The caret at the end of ` Review the notes`'s line, Return, `@tomorrow` typed on the English keyboard: the `@`
  /// list shows the seed's tomorrow as its one row, with no badge on a phone; a tap on it makes the new line exactly the
  /// chip (tomorrow, no time, a new event's id) and a plain space on the server, the keyboard kept, the list gone, and
  /// the line reads `Tomorrow` (slice 1f.3b, Task 5). Writes; the class's `setUp` puts the seed back.
  @MainActor
  func testAtTomorrowMakesAChip() async throws {
    let today = try Wrapper.today()
    let server = try chipsServer()
    let page = try Self.chipsPage
    let app = XCUIApplication.daythread(server: server.base, store: Wrapper.storeName())
    addTeardownBlock { app.terminate() }
    app.launch()
    XCTAssertTrue(app.buttons[dayHeader(today)].waitForExistence(timeout: 30), "today's title")

    let review = line(endingWith: " Review the notes", in: app)
    bringOnScreen(review, in: app)
    review.tapAtTheEnd()
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard up and settled")
    app.useKeyboard(.english)
    app.focusedLine.typeText("\n")
    app.focusedLine.typeText("@tomorrow")

    let panel = app.collectionViews["caretList"]
    let title = Words.nextDayLabel(today, adding: 1)
    XCTAssertTrue(panel.cells.staticTexts[title].waitForExistence(timeout: 5), "the list's row \(title)")
    XCTAssertFalse(panel.cells.staticTexts["Tomorrow"].exists, "no badge under the web's 900 points")
    let dateRow = panel.cells.containing(NSPredicate(format: "label == %@", title)).firstMatch

    // Before the touch: the new line is on the server, as typed, with no chip.
    try await server.requireSoon("the new line after Review the notes, with no chip") {
      guard let made = Self.contentAfterReview(in: try await server.document(of: page)) else { return false }
      return !made.contains { $0["type"] as? String == "dateMention" }
    }

    // The keyboard settled again, then the panel and its row on screen by their frames: inside the window, above the
    // keyboard, clear of the `@`'s line.
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard settled after typing")
    let window = app.windows.firstMatch.frame
    let keyboardTop = app.keyboards.firstMatch.frame.minY
    let atLine = app.focusedLine.frame
    let panelFrame = panel.frame
    XCTAssertTrue(window.contains(panelFrame), "the panel \(panelFrame) inside the window \(window)")
    XCTAssertLessThanOrEqual(panelFrame.maxY, keyboardTop - 10, "the panel \(panelFrame) clear of the keyboard")
    XCTAssertTrue(
      panelFrame.minY >= atLine.maxY + 10 || panelFrame.maxY <= atLine.minY - 10,
      "the panel \(panelFrame) clear of the at's line \(atLine)")
    XCTAssertTrue(panelFrame.contains(dateRow.frame), "the row \(dateRow.frame) wholly inside the panel \(panelFrame)")

    dateRow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

    let tomorrow = Words.iso(today, adding: 1)
    try await server.requireSoon("tomorrow's chip and a space after Review the notes", timeout: 10) {
      guard let made = Self.contentAfterReview(in: try await server.document(of: page)) else { return false }
      return Self.isAChipAndASpace(made, on: tomorrow)
    }
    XCTAssertEqual(app.keyboards.count, 1, "the line keeps the keyboard")
    XCTAssertTrue(dateRow.waitForNonExistence(timeout: 5), "the list's row gone")
    let spoken = app.focusedLine.value as? String
    XCTAssertTrue(spoken?.hasPrefix("Tomorrow") == true, "the new line reads \(String(describing: spoken))")
  }

  /// The caret at the end of ` Review the notes`'s line, Return, `@tomorrow 3pm` typed on the English keyboard: the `@`
  /// list shows the seed's tomorrow as its one row, highlighted; the keyboard's Return picks it, making the new line
  /// exactly the chip (tomorrow at 15:00, a new event's id) and a plain space on the server, and splits no line (slice
  /// 1f.3b, Task 6). Writes; the class's `setUp` puts the seed back.
  @MainActor
  func testReturnAtTheDateListMakesAChip() async throws {
    let today = try Wrapper.today()
    let server = try chipsServer()
    let page = try Self.chipsPage
    let app = XCUIApplication.daythread(server: server.base, store: Wrapper.storeName())
    addTeardownBlock { app.terminate() }
    app.launch()
    XCTAssertTrue(app.buttons[dayHeader(today)].waitForExistence(timeout: 30), "today's title")

    let review = line(endingWith: " Review the notes", in: app)
    bringOnScreen(review, in: app)
    review.tapAtTheEnd()
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard up and settled")
    app.useKeyboard(.english)
    app.focusedLine.typeText("\n")
    app.focusedLine.typeText("@tomorrow 3pm")

    let panel = app.collectionViews["caretList"]
    let title = Words.nextDayLabel(today, adding: 1)
    XCTAssertTrue(panel.cells.staticTexts[title].waitForExistence(timeout: 5), "the list's row \(title)")
    XCTAssertEqual(panel.cells.count, 1, "one row")
    let dateRow = panel.cells.containing(NSPredicate(format: "label == %@", title)).firstMatch
    XCTAssertTrue(dateRow.isSelected, "the row is highlighted")

    // Before the key: the new line is on the server as typed, with no chip, and the page's lines are counted.
    try await server.requireSoon("the new line after Review the notes, as typed") {
      guard let made = Self.contentAfterReview(in: try await server.document(of: page)) else { return false }
      return !made.contains { $0["type"] as? String == "dateMention" }
        && made.compactMap { $0["text"] as? String }.joined() == "@tomorrow 3pm"
    }
    let linesBefore = Self.lineCount(in: try await server.document(of: page))

    app.focusedLine.typeText("\n")

    let tomorrow = Words.iso(today, adding: 1)
    try await server.requireSoon("tomorrow's chip at 15:00 and a space after Review the notes", timeout: 10) {
      guard let made = Self.contentAfterReview(in: try await server.document(of: page)) else { return false }
      return Self.isAChipAndASpace(made, on: tomorrow, at: "15:00")
    }
    let linesAfter = Self.lineCount(in: try await server.document(of: page))
    XCTAssertEqual(linesAfter, linesBefore, "Return split a line")
    XCTAssertTrue(dateRow.waitForNonExistence(timeout: 5), "the list's row gone")
  }

  /// Every line of `document` (a page's blocks), nested ones included.
  private static func lineCount(in document: String) -> Int {
    func count(_ blocks: [[String: Any]]) -> Int {
      blocks.reduce(0) { $0 + 1 + count($1["children"] as? [[String: Any]] ?? []) }
    }
    let blocks = (try? JSONSerialization.jsonObject(with: Data(document.utf8))) as? [[String: Any]] ?? []
    return count(blocks)
  }

  /// The stored words of the line right after ` Review the notes` in `document` (a page's blocks), if there is one.
  private static func contentAfterReview(in document: String) -> [[String: Any]]? {
    guard let blocks = try? JSONSerialization.jsonObject(with: Data(document.utf8)) as? [[String: Any]],
      let review = blocks.firstIndex(where: { block in
        (block["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String }.joined() == " Review the notes"
      }),
      review + 1 < blocks.count
    else { return nil }
    return blocks[review + 1]["content"] as? [[String: Any]] ?? []
  }

  /// Whether `content` is exactly a chip of `date` at `time` (`""`, none) and a new event's id (a lowercased version 4
  /// UUID, as the web makes them), then a plain space.
  private static func isAChipAndASpace(_ content: [[String: Any]], on date: String, at time: String = "") -> Bool {
    let uuid = "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$"
    guard content.count == 2, content[0]["type"] as? String == "dateMention",
      let props = content[0]["props"] as? [String: Any], props.count == 3,
      props["date"] as? String == date, props["time"] as? String == time,
      let eventId = props["eventId"] as? String, eventId.range(of: uuid, options: .regularExpression) != nil,
      content[1]["type"] as? String == "text", content[1]["text"] as? String == " ",
      (content[1]["styles"] as? [String: Any])?.isEmpty == true
    else { return false }
    return true
  }

  // MARK: The looks, on request

  /// The pills on the real screen, kept as screenshots for a person to judge (on request:
  /// `TEST_RUNNER_DAYTHREAD_CHIPS_LOOKS=1`). Default size, light.
  @MainActor
  func testLooksAtTheDefaultSizeInLight() throws {
    try looks(largest: false, dark: false)
  }

  /// As `testLooksAtTheDefaultSizeInLight`, dark.
  @MainActor
  func testLooksAtTheDefaultSizeInDark() throws {
    try looks(largest: false, dark: true)
  }

  /// As `testLooksAtTheDefaultSizeInLight`, at the largest text size.
  @MainActor
  func testLooksAtTheLargestSizeInLight() throws {
    try looks(largest: true, dark: false)
  }

  /// As `testLooksAtTheLargestSizeInLight`, dark.
  @MainActor
  func testLooksAtTheLargestSizeInDark() throws {
    try looks(largest: true, dark: true)
  }

  /// One launch over the seed's page: the to-do's row with its pill; `Notes`' lines with pills at a line's start and
  /// end; `Trip`'s heading pill with its year and the long line's pill on the line it wraps to; then the caret put at
  /// the end of `Standup`'s line, beside its pill, shot three times (the caret blinks). Nothing is typed, so nothing is
  /// written. The text size by the app's launch argument, the appearance by `XCUIDevice`, put back to light.
  @MainActor
  private func looks(largest: Bool, dark: Bool) throws {
    guard ProcessInfo.processInfo.environment["DAYTHREAD_CHIPS_LOOKS"] == "1" else {
      throw XCTSkip("on request: TEST_RUNNER_DAYTHREAD_CHIPS_LOOKS=1")
    }
    addTeardownBlock { XCUIDevice.shared.appearance = .light }
    XCUIDevice.shared.appearance = dark ? .dark : .light
    let named = "\(largest ? "largest" : "default")-\(dark ? "dark" : "light")"
    let app = XCUIApplication.daythread(server: try chipsServer().base, store: Wrapper.storeName())
    if largest {
      app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    }
    addTeardownBlock { app.terminate() }
    app.launch()
    XCTAssertTrue(app.buttons[dayHeader(try Wrapper.today())].waitForExistence(timeout: 30), "today's title, \(named)")

    let plumbersCircle = app.circle("Tomorrow · 3 PM Call the plumber")
    XCTAssertTrue(tryToBringOnScreen(plumbersCircle, in: app), "the to-do's row, \(named)")
    keepScreenshot("todo-\(named)")

    let call = line(endingWith: " Call Sam", in: app)
    let standup = app.textViews.matching(NSPredicate(format: "value BEGINSWITH %@", "Standup ")).firstMatch
    XCTAssertTrue(tryToBringOnScreen(call, in: app), "Call Sam's line, \(named)")
    XCTAssertTrue(tryToBringOnScreen(standup, in: app), "Standup's line, \(named)")
    keepScreenshot("notes-\(named)")

    let trip = app.textViews.matching(NSPredicate(format: "value BEGINSWITH %@", "Trip ")).firstMatch
    let long = app.textViews.matching(NSPredicate(format: "value BEGINSWITH %@", "Pack the tent")).firstMatch
    XCTAssertTrue(tryToBringOnScreen(trip, in: app), "Trip's heading, \(named)")
    keepScreenshot("trip-\(named)")
    XCTAssertTrue(tryToBringOnScreen(long, in: app), "the long line, \(named)")
    keepScreenshot("long-\(named)")

    XCTAssertTrue(tryToBringOnScreen(standup, in: app), "Standup's line again, \(named)")
    if largest {
      // At the largest size the pill takes the whole of the line it wraps to, so a tap at the line's end lands on the
      // pill, today's, which does nothing (Ruling 1). The tap goes after `Standup` on the first line instead (the caret
      // before the pill), and the right arrow then puts the caret after the pill, at the line's end.
      standup.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.25)).tap()
    } else {
      standup.tapAtTheEnd()
    }
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard is up, \(named)")
    let focused = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: standup)
    XCTAssertEqual(XCTWaiter.wait(for: [focused], timeout: 10), .completed, "the caret in Standup's line, \(named)")
    XCTAssertTrue(tryToBringOnScreen(standup, in: app), "Standup's line above the keyboard, \(named)")
    shootTheCaret("caret-standup-\(named)")
    if largest {
      standup.typeKey(.rightArrow, modifierFlags: [])
      shootTheCaret("caret-after-standup-pill-\(named)")
    }
  }

  /// Three shots of the screen a third of a second apart: the caret blinks.
  @MainActor
  private func shootTheCaret(_ name: String) {
    for shot in 1...3 {
      keepScreenshot("\(name)-\(shot)")
      RunLoop.current.run(until: Date().addingTimeInterval(0.35))
    }
  }

  /// The device's screen, kept in the test results.
  @MainActor
  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  /// Whether `call` stands above `review` on screen.
  @MainActor
  private func callStandsFirst(_ call: XCUIElement, _ review: XCUIElement) -> Bool {
    call.exists && review.exists && call.frame.midY < review.frame.midY
  }

  /// Presses `held`'s pill for a second and drags it to `fraction` of `landing`'s height, holding there half a second.
  @MainActor
  private func movePill(of held: XCUIElement, onto landing: XCUIElement, at fraction: CGFloat, in app: XCUIApplication) {
    bringOnScreen(landing, in: app)
    bringOnScreen(held, in: app)
    XCTAssertTrue(framed(landing, in: app), "\(landing) is on screen with \(held)")
    pillPoint(of: held).press(
      forDuration: 1.0, thenDragTo: landing.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: fraction)),
      withVelocity: 400, thenHoldForDuration: 0.5)
  }

  /// Waits up to five seconds for `holds`.
  @MainActor
  private func soon(_ holds: @escaping () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(5)
    repeat {
      if holds() { return true }
      RunLoop.current.run(until: Date().addingTimeInterval(0.2))
    } while Date() < deadline
    return holds()
  }
}
