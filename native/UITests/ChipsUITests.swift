import XCTest

/// A date chip's pill by a real touch, on the chips server (`native/scripts/ui-test.sh`, port 3751): a tap on it opens
/// its day, the keyboard put away, though the caret was in another line (Review Focus 1); a long press on it lifts its
/// row, as one on its words does (fix 1: the pill starts no drag of its own); VoiceOver reads each chip as its pill's
/// words; `@` makes a chip by a tap and by Return; and, on request, the pills as they look
/// (`TEST_RUNNER_DAYTHREAD_CHIPS_LOOKS=1`) and the `@` list as it looks (`TEST_RUNNER_DAYTHREAD_DATE_LIST_LOOKS=1`).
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

  // MARK: The date list's looks, on request

  /// The `@` list on the real screen, kept as screenshots for a person to judge (on request:
  /// `TEST_RUNNER_DAYTHREAD_DATE_LIST_LOOKS=1`; slice 1f.3b, Task 9), at the default and the largest text size (the
  /// app's launch argument), light and dark (`XCUIDevice`, put back to light in a synchronous teardown, pass or fail).
  /// Each look is three fresh launches, the seed put back after each: `@` in a new line after `Review the notes` (the
  /// four days from the seed's today, the first highlighted), then `tomorrow 3pm` typed (one row), then Return (the chip
  /// made, the caret after it); `@` in a new line after the page's last line, just over the keyboard (the panel above
  /// it), then `Nov` typed (the hint); and `@` in the seed's empty line under `Events`, high on the screen (the panel
  /// below it, at both sizes). Where the panel lies is the placement's: each shot asserts the rows it shows by
  /// their titles, with no badge (a phone is under the web's 900 points), the panel inside the window and at least 10
  /// points clear of the keyboard and of the `@`'s line. All four days are asserted whole at the default size; at the
  /// largest the panel is bounded by the room beside the line and the list scrolls, so at least the first two are
  /// asserted whole (the floor; the iPhone 17 shows three and part of a fourth).
  @MainActor
  func testTheDateListLooks() async throws {
    guard ProcessInfo.processInfo.environment["DAYTHREAD_DATE_LIST_LOOKS"] == "1" else {
      throw XCTSkip("on request: TEST_RUNNER_DAYTHREAD_DATE_LIST_LOOKS=1")
    }
    addTeardownBlock { XCUIDevice.shared.appearance = .light }
    // Read through the server here, not `chipsSeedDocument()`: a main-actor test cannot send `self` to it.
    let server = try chipsServer()
    let seed = try await server.document(of: try Self.chipsPage)
    for largest in [false, true] {
      for dark in [false, true] {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        try await dateListLooks(largest: largest, dark: dark, seed: seed)
      }
    }
  }

  @MainActor
  private func dateListLooks(largest: Bool, dark: Bool, seed: String) async throws {
    let named = "\(largest ? "largest" : "default")-\(dark ? "dark" : "light")"
    let today = try Wrapper.today()
    let server = try chipsServer()
    let page = try Self.chipsPage
    let fourDays = (0..<4).map { Words.nextDayLabel(today, adding: $0) }
    let tomorrowsTitle = Words.nextDayLabel(today, adding: 1)

    // The four days, one row, the chip made, in a new line after `Review the notes`.
    var app = try launchForLooks(largest: largest)
    XCTAssertTrue(app.buttons[dayHeader(today)].waitForExistence(timeout: 30), "today's title, \(named)")
    let review = line(endingWith: " Review the notes", in: app)
    bringOnScreen(review, in: app)
    // At the largest size the line wraps to three lines, the last one `notes`: the tap goes at that line's end.
    review.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: largest ? 0.9 : 0.5)).tap()
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard up and settled, \(named)")
    app.useKeyboard(.english)
    XCTAssertTrue(
      app.focusedLine.waitForValue("\(Words.nextDayLabel(today, adding: -1)) Review the notes", timeout: 5),
      "the caret in Review the notes, \(named)")
    app.focusedLine.typeText("\n")
    XCTAssertTrue(app.focusedLine.waitForValue("", timeout: 5), "a new line after Review the notes, \(named)")
    app.focusedLine.typeText("@")
    lookAtTheDates(fourDays, largest: largest, in: app, "four-days-after-review-\(named)")
    app.focusedLine.typeText("tomorrow 3pm")
    lookAtTheDates([tomorrowsTitle], largest: largest, in: app, "tomorrow-3pm-\(named)")

    app.focusedLine.typeText("\n")
    let tomorrow = Words.iso(today, adding: 1)
    try await server.requireSoon("tomorrow's chip at 15:00 and a space after Review the notes, \(named)", timeout: 10) {
      guard let made = Self.contentAfterReview(in: try await server.document(of: page)) else { return false }
      return Self.isAChipAndASpace(made, on: tomorrow, at: "15:00")
    }
    let panel = app.collectionViews["caretList"]
    XCTAssertTrue(panel.cells.firstMatch.waitForNonExistence(timeout: 5), "the list gone after the pick, \(named)")
    let madeLine = app.focusedLine
    let reads = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "value BEGINSWITH %@", "Tomorrow · 3 PM"), object: madeLine)
    XCTAssertEqual(XCTWaiter.wait(for: [reads], timeout: 5), .completed, "the new line reads its chip, \(named)")
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard kept, \(named)")
    XCTAssertTrue(framed(madeLine, in: app), "the chip's line on screen above the keyboard, \(named)")
    print("the look chip-made-\(named): the line \(madeLine.frame), keyboard top \(app.keyboards.firstMatch.frame.minY)")
    // The caret blinks: three shots a third of a second apart, the one showing it kept as evidence.
    shootTheCaret("chip-made-\(named)")
    try await putTheChipsSeedBack(seed, closing: app, named)

    // The panel above an `@` typed in a line just over the keyboard (the page's last line), then the hint for `Nov`.
    app = try launchForLooks(largest: largest)
    XCTAssertTrue(app.buttons[dayHeader(today)].waitForExistence(timeout: 30), "today's title, \(named)")
    // The page's last line wraps (to three lines at the default size): the tap goes at its last line's end, 8 points
    // above its bottom, so Return makes a new line after it rather than splitting it.
    let longLine = line(endingWith: " and leave early", in: app)
    bringOnScreen(longLine, in: app)
    let longWords = longLine.value as? String ?? ""
    longLine.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 1)).withOffset(CGVector(dx: 0, dy: -8)).tap()
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard up and settled, \(named)")
    app.useKeyboard(.english)
    XCTAssertTrue(app.focusedLine.waitForValue(longWords, timeout: 5), "the caret in the page's last line, \(named)")
    app.focusedLine.typeText("\n")
    XCTAssertTrue(app.focusedLine.waitForValue("", timeout: 5), "a new line at the page's end, \(named)")
    XCTAssertTrue(app.line(longWords).exists, "the last line kept whole before the new line, \(named)")
    app.focusedLine.typeText("@")
    let above = lookAtTheDates(fourDays, largest: largest, in: app, "four-days-above-the-keyboard-\(named)")
    XCTAssertLessThan(above.panel.maxY, above.atLine.minY, "the panel above the `@`'s line, \(named)")
    app.focusedLine.typeText("Nov")
    lookAtTheHint(in: app, "nov-hint-\(named)")
    try await putTheChipsSeedBack(seed, closing: app, named)

    // The four days below an `@`: the seed's one empty line (under `Events`). With the page at its top that line sits
    // low (the panel opens above it). So the caret goes first to the end of `Review the notes` and Return makes a new
    // line there, which brings the keyboard up and scrolls the page to its end; the line under `Events` then stands
    // high on the screen, and a tap puts the caret in it with the keyboard kept.
    // The panel opens below it at both sizes (at the largest, two rows whole and the third cut by the panel's edge).
    app = try launchForLooks(largest: largest)
    XCTAssertTrue(app.buttons[dayHeader(today)].waitForExistence(timeout: 30), "today's title, \(named)")
    let reviewAgain = line(endingWith: " Review the notes", in: app)
    bringOnScreen(reviewAgain, in: app)
    reviewAgain.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: largest ? 0.9 : 0.5)).tap()
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard up and settled, \(named)")
    app.useKeyboard(.english)
    app.focusedLine.typeText("\n")
    XCTAssertTrue(app.focusedLine.waitForValue("", timeout: 5), "a new line after Review the notes, \(named)")
    // The new line has the caret; the other empty line is the one under `Events`.
    let emptyLine = app.textViews.matching(
      NSPredicate(format: "value == %@ AND hasKeyboardFocus == false", "")).firstMatch
    bringOnScreen(emptyLine, in: app)
    emptyLine.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard still up and settled, \(named)")
    XCTAssertTrue(app.focusedLine.waitForValue("", timeout: 5), "the caret in the empty line under Events, \(named)")
    app.focusedLine.typeText("@")
    let below = lookAtTheDates(fourDays, largest: largest, in: app, "four-days-below-\(named)")
    XCTAssertGreaterThanOrEqual(
      below.panel.minY, below.atLine.maxY, "the panel \(below.panel) below the `@`'s line \(below.atLine), \(named)")
    try await putTheChipsSeedBack(seed, closing: app, named)
  }

  /// The app on the chips server, at the largest text size when `largest` (the app's launch argument), not launched.
  @MainActor
  private func launchForLooks(largest: Bool) throws -> XCUIApplication {
    let app = XCUIApplication.daythread(server: try chipsServer().base, store: Wrapper.storeName())
    if largest {
      app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    }
    app.launch()
    return app
  }

  /// Waits for the `@` list to show `titles` (the first ones of them at the largest size), then checks the panel and
  /// keeps a screenshot named `name`. Asserts: the rows wholly inside the panel, top to bottom, are `titles`' first ones,
  /// all of them at the default size and two at least at the largest, each title whole in its row; the first
  /// highlighted; no badge; the panel inside the window, at least 10 points inside its sides (R21) and clear of the
  /// keyboard and of the `@`'s line. Returns the panel's and the line's frames.
  @MainActor
  @discardableResult
  private func lookAtTheDates(
    _ titles: [String], largest: Bool, in app: XCUIApplication, _ name: String
  ) -> (panel: CGRect, atLine: CGRect) {
    let panel = app.collectionViews["caretList"]
    let first = panel.cells.matching(NSPredicate(format: "label == %@", titles[0])).firstMatch
    XCTAssertTrue(first.waitForExistence(timeout: 5), "the list's first row \(titles[0]), \(name)")
    let others = panel.cells.matching(NSPredicate(format: "NOT (label IN %@)", titles)).firstMatch
    XCTAssertTrue(others.waitForNonExistence(timeout: 5), "the list holds only \(titles), \(name)")
    let (panelFrame, atLine) = checkThePanel(panel, in: app, name)

    let shownRows = panel.cells.allElementsBoundByIndex
      .filter { panelFrame.insetBy(dx: -0.5, dy: -0.5).contains($0.frame) }
      .sorted { $0.frame.minY < $1.frame.minY }
    let shown = shownRows.map(\.label)
    let wanted = largest ? min(2, titles.count) : titles.count
    XCTAssertGreaterThanOrEqual(shown.count, wanted, "\(wanted) rows wholly in the panel \(panelFrame), \(name): \(shown)")
    XCTAssertEqual(shown, Array(titles.prefix(shown.count)), "the rows shown, top to bottom, \(name)")
    XCTAssertTrue(first.isSelected, "\(titles[0]) highlighted, \(name)")
    for shownRow in shownRows {
      let title = shownRow.staticTexts[shownRow.label]
      XCTAssertTrue(title.exists, "\(shownRow.label)'s title drawn, \(name)")
      XCTAssertTrue(
        shownRow.frame.insetBy(dx: -0.5, dy: -0.5).contains(title.frame),
        "\(shownRow.label)'s title \(title.frame) whole in its row \(shownRow.frame), \(name)")
    }
    let badges = ["Today", "Tomorrow", "in 2 days", "in 3 days", "All day", "3:00 PM"]
    let badge = panel.staticTexts.matching(NSPredicate(format: "label IN %@", badges)).firstMatch
    XCTAssertFalse(badge.exists, "no badge under the web's 900 points, \(name)")
    print("the look \(name): panel \(panelFrame), the at's line \(atLine), keyboard top "
      + "\(app.keyboards.firstMatch.frame.minY), rows shown \(shown) \(shownRows.map(\.frame))")
    keepScreenshot(name)
    return (panelFrame, atLine)
  }

  /// Waits for the `@` list to show the hint alone (`Keep typing a date`), then checks it is wholly in the panel and not
  /// highlighted, checks the panel as `lookAtTheDates` does, and keeps a screenshot named `name`.
  @MainActor
  private func lookAtTheHint(in app: XCUIApplication, _ name: String) {
    let panel = app.collectionViews["caretList"]
    // The hint row reads as static text (Ruling 4), so it is no cell: the row is the first static text so named, its
    // value the subtitle.
    let hint = panel.staticTexts.matching(NSPredicate(format: "label == %@", "Keep typing a date")).firstMatch
    XCTAssertTrue(hint.waitForExistence(timeout: 5), "the hint row, \(name)")
    XCTAssertEqual(hint.value as? String, "Nov 20 · Fri · 3pm", "the hint's subtitle, \(name)")
    XCTAssertEqual(panel.cells.count, 0, "no date row beside the hint, \(name)")
    let (panelFrame, atLine) = checkThePanel(panel, in: app, name)
    XCTAssertTrue(
      panelFrame.insetBy(dx: -0.5, dy: -0.5).contains(hint.frame),
      "the hint \(hint.frame) wholly in the panel \(panelFrame), \(name)")
    XCTAssertFalse(hint.isSelected, "the hint is never highlighted, \(name)")
    print("the look \(name): panel \(panelFrame), the at's line \(atLine), keyboard top "
      + "\(app.keyboards.firstMatch.frame.minY), the hint \(hint.frame) value \(String(describing: hint.value))")
    keepScreenshot(name)
  }

  /// The keyboard settled (the page may move under it), then the panel's frame against the window, the keyboard and the
  /// `@`'s line (the focused line). Returns the panel's and the line's frames.
  @MainActor
  private func checkThePanel(_ panel: XCUIElement, in app: XCUIApplication, _ name: String) -> (CGRect, CGRect) {
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard settled, \(name)")
    let window = app.windows.firstMatch.frame
    let keyboardTop = app.keyboards.firstMatch.frame.minY
    let atLine = app.focusedLine.frame
    let panelFrame = panel.frame
    XCTAssertTrue(window.contains(panelFrame), "the panel \(panelFrame) inside the window \(window), \(name)")
    XCTAssertTrue(
      panelFrame.minX >= window.minX + 10 - 0.5 && panelFrame.maxX <= window.maxX - 10 + 0.5,
      "the panel \(panelFrame) at least 10 points inside the window's sides \(window), \(name)")
    XCTAssertLessThanOrEqual(
      panelFrame.maxY, keyboardTop - 10, "the panel \(panelFrame) clear of the keyboard at \(keyboardTop), \(name)")
    XCTAssertTrue(
      panelFrame.minY >= atLine.maxY + 10 || panelFrame.maxY <= atLine.minY - 10,
      "the panel \(panelFrame) clear of the at's line \(atLine), \(name)")
    return (panelFrame, atLine)
  }

  /// Ends the app once its change reached the server, and puts today's page back as the seed wrote it, for the next
  /// look (the class's own restore runs once, when the test ends).
  @MainActor
  private func putTheChipsSeedBack(_ seed: String, closing app: XCUIApplication, _ name: String) async throws {
    let server = try chipsServer()
    let page = try Self.chipsPage
    try await server.requireSoon("the look's change saved, \(name)") {
      try await !server.document(of: page).utf8.elementsEqual(seed.utf8)
    }
    app.terminate()
    if try await !server.document(of: page).utf8.elementsEqual(seed.utf8) {
      try await server.requireSave(pageId: page, document: seed)
    }
    try await server.requireSoon("today's chips page as the seed wrote it, \(name)") {
      try await server.document(of: page).utf8.elementsEqual(seed.utf8)
    }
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
