import XCTest

/// The list at the caret (`native-phase-1.md` §19.5, slice 1f.2) by real touches, on the lines server
/// (`native/scripts/ui-test.sh`, port 3750): a `/` typed in a new line opens the panel at it, and a tap on a row picks
/// it, saved to the server, the keyboard kept.
///
/// Each test reads today's page as the seed wrote it in `setUp` and has it put back when it ends (`LinesSeed.swift`);
/// a restore that does not land stops the class. On request, the list as it looks
/// (`TEST_RUNNER_DAYTHREAD_SLASH_LOOKS=1`).
final class SlashUITests: XCTestCase, LinesSeedTests {
  /// Today's page as the seed wrote it, read in `setUp`.
  private var seed = ""

  override func setUp() async throws {
    continueAfterFailure = false
    try await stopIfTheSeedChanged()
    seed = try await seedDocument()
    restoreTheSeedWhenDone(seed)
  }

  @MainActor
  private func openToday(arguments: [String] = []) throws -> XCUIApplication {
    let app = XCUIApplication.daythread(server: try linesServer().base, store: Wrapper.storeName())
    app.launchArguments += arguments
    app.launch()
    XCTAssertTrue(app.buttons[dayHeader(try Wrapper.today())].waitForExistence(timeout: 30), "today's title")
    XCTAssertTrue(app.line("TODO").waitForExistence(timeout: 30), "today's page")
    return app
  }

  /// The line right after `Long walk` in the page's order, if any.
  private static func afterWalk(_ lines: [SeededServer.Line]) -> SeededServer.Line? {
    guard let walk = lines.firstIndex(where: { $0.words == "Long walk" }), walk + 1 < lines.count else { return nil }
    return lines[walk + 1]
  }

  /// The caret at the end of `Long walk`, Return, `/`: the panel lies above the keyboard and clear of the `/`'s line;
  /// a tap on its `Heading 2` row makes the new line a heading of level 2 with no words on the server, and nothing else
  /// changes there (no line added at the page's end: the touch was the panel's, not the page's); the line keeps the
  /// keyboard and the list goes.
  @MainActor
  func testSlashListPicksHeadingByTouch() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let seedLines = try await server.lines(of: page)
    XCTAssertEqual(Self.afterWalk(seedLines)?.type, "heading", "the seed: Notes after Long walk")

    let app = try openToday()
    let walk = app.line("Long walk")
    bringOnScreen(walk, in: app)
    walk.tapAtTheEnd()
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard up and settled")
    app.useKeyboard(.english)
    app.focusedLine.typeText("\n")
    app.focusedLine.typeText("/")

    let panel = app.collectionViews["caretList"]
    let headingRow = panel.cells.matching(NSPredicate(format: "label == %@", "Heading 2")).firstMatch
    XCTAssertTrue(panel.cells.staticTexts["Heading 2"].waitForExistence(timeout: 5), "the list's Heading 2 row")

    // Before the touch: the new line is a bullet on the server, not yet a heading.
    try await server.waitForLines(of: page, timeout: 10, "a bullet right after Long walk") { lines in
      Self.afterWalk(lines)?.type == "bulletListItem"
    }

    // The keyboard settled again (the page moved under it with the new line), then the panel and the row on screen by
    // their frames: inside the window, above the keyboard, clear of the `/`'s line (the panel may cover other lines).
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard settled after typing")
    let window = app.windows.firstMatch.frame
    let keyboardTop = app.keyboards.firstMatch.frame.minY
    let slashLine = app.focusedLine.frame
    let panelFrame = panel.frame
    XCTAssertTrue(window.contains(panelFrame), "the panel \(panelFrame) inside the window \(window)")
    XCTAssertLessThanOrEqual(panelFrame.maxY, keyboardTop - 10, "the panel \(panelFrame) clear of the keyboard")
    XCTAssertTrue(
      panelFrame.minY >= slashLine.maxY + 10 || panelFrame.maxY <= slashLine.minY - 10,
      "the panel \(panelFrame) clear of the slash's line \(slashLine)")
    for _ in 0..<5 where !panelFrame.contains(headingRow.frame) {
      let middle = panel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      middle.press(
        forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: -52)), withVelocity: .slow,
        thenHoldForDuration: 0.1)
    }
    XCTAssertTrue(
      panelFrame.contains(headingRow.frame), "the row \(headingRow.frame) wholly inside the panel \(panelFrame)")

    headingRow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

    try await server.waitForLines(of: page, timeout: 10, "a heading with no words right after Long walk") { lines in
      guard let made = Self.afterWalk(lines) else { return false }
      return made.type == "heading" && made.words.isEmpty
    }
    let stored = try await server.document(of: page)
    let blocks = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(stored.utf8)) as? [[String: Any]])
    let walkIndex = try XCTUnwrap(blocks.firstIndex { block in
      (block["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String }.joined() == "Long walk"
    })
    let props = try XCTUnwrap(blocks[walkIndex + 1]["props"] as? [String: Any])
    XCTAssertEqual(props["level"] as? Int, 2)
    // Exactly the pick: the seed's lines with the heading after Long walk, nothing appended at the end.
    let held = try await server.lines(of: page)
    var wanted = seedLines.map { "\($0.type) \($0.words)" }
    let walkLine = try XCTUnwrap(seedLines.firstIndex { $0.words == "Long walk" })
    wanted.insert("heading ", at: walkLine + 1)
    XCTAssertEqual(held.map { "\($0.type) \($0.words)" }, wanted)

    XCTAssertEqual(app.keyboards.count, 1, "the line keeps the keyboard")
    XCTAssertEqual(app.focusedLine.value as? String, "", "the caret in the picked line")
    XCTAssertTrue(headingRow.waitForNonExistence(timeout: 5), "the list's row gone")
  }

  /// Waits up to `timeout` seconds for `cell` to be drawn selected (the list's highlight, Ruling 6).
  @MainActor
  private func waitUntilSelected(_ cell: XCUIElement, timeout: TimeInterval) -> Bool {
    let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: cell)
    return XCTWaiter.wait(for: [selected], timeout: timeout) == .completed
  }

  /// The caret at the end of `Long walk`, Return, `/sub`: the list shows `Heading 2` highlighted and `Heading 3`; the
  /// down arrow, sent as a hardware key with the software keyboard up, moves the highlight to `Heading 3`, and the
  /// keyboard's Return picks it: the server holds a heading of level 3 with no words after `Long walk`, and nothing
  /// else changes there (Return did not split the line).
  @MainActor
  func testSlashListPicksByReturn() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let seedLines = try await server.lines(of: page)
    XCTAssertEqual(Self.afterWalk(seedLines)?.type, "heading", "the seed: Notes after Long walk")

    let app = try openToday()
    let walk = app.line("Long walk")
    bringOnScreen(walk, in: app)
    walk.tapAtTheEnd()
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard up and settled")
    app.useKeyboard(.english)
    app.focusedLine.typeText("\n")
    app.focusedLine.typeText("/sub")

    let panel = app.collectionViews["caretList"]
    let secondRow = panel.cells.matching(NSPredicate(format: "label == %@", "Heading 2")).firstMatch
    let thirdRow = panel.cells.matching(NSPredicate(format: "label == %@", "Heading 3")).firstMatch
    XCTAssertTrue(secondRow.waitForExistence(timeout: 5), "the list's Heading 2 row")
    XCTAssertTrue(thirdRow.waitForExistence(timeout: 5), "the list's Heading 3 row")
    XCTAssertEqual(panel.cells.count, 2, "the rows of /sub")

    // Before the key: Heading 2 highlighted, not Heading 3, and the new line a bullet on the server.
    XCTAssertTrue(waitUntilSelected(secondRow, timeout: 5), "Heading 2 highlighted at the start")
    XCTAssertFalse(thirdRow.isSelected, "Heading 3 highlighted before the key")
    try await server.waitForLines(of: page, timeout: 10, "a bullet /sub right after Long walk") { lines in
      guard let made = Self.afterWalk(lines) else { return false }
      return made.type == "bulletListItem" && made.words == "/sub"
    }

    app.focusedLine.typeKey(.downArrow, modifierFlags: [])

    XCTAssertTrue(waitUntilSelected(thirdRow, timeout: 5), "the down arrow moved the highlight to Heading 3")
    XCTAssertFalse(secondRow.isSelected, "Heading 2 still highlighted")

    app.focusedLine.typeText("\n")

    try await server.waitForLines(of: page, timeout: 10, "a heading with no words right after Long walk") { lines in
      guard let made = Self.afterWalk(lines) else { return false }
      return made.type == "heading" && made.words.isEmpty
    }
    let stored = try await server.document(of: page)
    let blocks = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(stored.utf8)) as? [[String: Any]])
    let walkIndex = try XCTUnwrap(blocks.firstIndex { block in
      (block["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String }.joined() == "Long walk"
    })
    let props = try XCTUnwrap(blocks[walkIndex + 1]["props"] as? [String: Any])
    XCTAssertEqual(props["level"] as? Int, 3)
    // Exactly the pick: the seed's lines with the heading after Long walk, no line split off.
    let held = try await server.lines(of: page)
    var wanted = seedLines.map { "\($0.type) \($0.words)" }
    let walkLine = try XCTUnwrap(seedLines.firstIndex { $0.words == "Long walk" })
    wanted.insert("heading ", at: walkLine + 1)
    XCTAssertEqual(held.map { "\($0.type) \($0.words)" }, wanted)

    XCTAssertEqual(app.keyboards.count, 1, "the line keeps the keyboard")
    XCTAssertEqual(app.focusedLine.value as? String, "", "the caret in the picked line")
    XCTAssertTrue(thirdRow.waitForNonExistence(timeout: 5), "the list's row gone")
  }

  // MARK: The looks, on request

  /// The nine rows in the web's order (`SlashList.all`).
  private static let nine = [
    "Task", "Bullet List", "Heading 2", "Heading 1", "Heading 3", "Quote", "Numbered List", "Body", "Separator",
  ]

  /// The rows `/h` lists (`lists/slash.json`'s case `h`, the app's subset).
  private static let filteredByH = ["Heading 2", "Heading 1", "Heading 3", "Body", "Separator"]

  /// The list on the real screen, kept as screenshots for a person to judge (on request:
  /// `TEST_RUNNER_DAYTHREAD_SLASH_LOOKS=1`), at the default and the largest text size (the app's launch argument), light
  /// and dark (`XCUIDevice`, put back to light in a synchronous teardown, pass or fail). Each look is a fresh launch,
  /// the seed put back after it: `/` in a new line after `Long walk` (the nine rows, `Task` highlighted), then `h`
  /// typed (five rows); `/` in a new line after `Slept well` near the top of the screen; `/` at `Basil`'s end (a nested
  /// line: the three headings refused). Where the panel lies, above or below the `/`, is the placement's: each shot
  /// asserts the rows it shows by their titles, the panel inside the window, at least 10 points inside its sides (R21)
  /// and at least 10 points clear of the keyboard and of the `/`'s line, and at the largest size at least two and a half rows tall with its titles whole.
  @MainActor
  func testTheSlashListLooks() async throws {
    guard ProcessInfo.processInfo.environment["DAYTHREAD_SLASH_LOOKS"] == "1" else {
      throw XCTSkip("on request: TEST_RUNNER_DAYTHREAD_SLASH_LOOKS=1")
    }
    addTeardownBlock { XCUIDevice.shared.appearance = .light }
    for largest in [false, true] {
      for dark in [false, true] {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        try await looks(largest: largest, dark: dark)
      }
    }
  }

  @MainActor
  private func looks(largest: Bool, dark: Bool) async throws {
    let named = "\(largest ? "largest" : "default")-\(dark ? "dark" : "light")"
    let arguments =
      largest ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : []

    var app = try openToday(arguments: arguments)
    try startLine(after: "Long walk", in: app)
    app.focusedLine.typeText("/")
    try lookAtTheList(Self.nine, highlighted: "Task", largest: largest, in: app, "after-long-walk-\(named)")
    app.focusedLine.typeText("h")
    try lookAtTheList(Self.filteredByH, highlighted: "Heading 2", largest: largest, in: app, "filtered-h-\(named)")
    try await putTheSeedBack(closing: app)

    app = try openToday(arguments: arguments)
    let slept = app.line("Slept well")
    bringNearTheTop(slept, in: app)
    try startLine(after: "Slept well", in: app)
    app.focusedLine.typeText("/")
    try lookAtTheList(Self.nine, highlighted: "Task", largest: largest, in: app, "after-slept-well-\(named)")
    try await putTheSeedBack(closing: app)

    app = try openToday(arguments: arguments)
    let basil = app.line("Basil")
    bringOnScreen(basil, in: app)
    basil.tapAtTheEnd()
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard up and settled, \(named)")
    app.useKeyboard(.english)
    XCTAssertTrue(app.focusedLine.waitForValue("Basil", timeout: 5), "the caret in Basil, \(named)")
    app.focusedLine.typeText("/")
    let shown = try lookAtTheList(
      Self.nine, highlighted: "Task", largest: largest, in: app, "nested-basil-\(named)")
    for title in shown {
      let refused = title.hasPrefix("Heading")
      let row = app.collectionViews["caretList"].cells.matching(NSPredicate(format: "label == %@", title)).firstMatch
      XCTAssertEqual(row.isEnabled, !refused, "\(title) \(refused ? "refused" : "pickable") in Basil, \(named)")
    }
    XCTAssertTrue(shown.contains("Heading 2"), "a heading row among those shown in Basil, \(named): \(shown)")
    try await putTheSeedBack(closing: app)
  }

  /// The caret at the end of `words`' line, the keyboard settled and turned to English, then Return: a new empty line.
  @MainActor
  private func startLine(after words: String, in app: XCUIApplication) throws {
    let line = app.line(words)
    bringOnScreen(line, in: app)
    line.tapAtTheEnd()
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard up and settled")
    app.useKeyboard(.english)
    XCTAssertTrue(app.focusedLine.waitForValue(words, timeout: 5), "the caret in \(words)")
    app.focusedLine.typeText("\n")
    XCTAssertTrue(app.focusedLine.waitForValue("", timeout: 5), "a new line after \(words)")
  }

  /// Drags the page until `element`'s top is within 40 points under the navigation bar, or the page goes no further.
  @MainActor
  private func bringNearTheTop(_ element: XCUIElement, in app: XCUIApplication) {
    bringOnScreen(element, in: app)
    let list = app.collectionViews.firstMatch
    for _ in 0..<10 {
      let top = app.navigationBars.firstMatch.frame.maxY
      let before = element.frame.minY
      let gap = before - (top + 20)
      guard gap > 20 else { return }
      let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
      start.press(
        forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -min(gap, 300))), withVelocity: .slow,
        thenHoldForDuration: 0.1)
      guard element.exists, element.frame.minY < before - 1 else { return }
    }
  }

  /// Waits for the list to show the first rows of `titles`, then checks the panel and keeps a screenshot named `name`.
  /// Asserts: the rows shown (wholly inside the panel, top to bottom) are `titles`' first ones, two at least, with
  /// `highlighted` selected; the panel inside the window, at least 10 points inside its sides (R21) and clear of the
  /// keyboard and of the `/`'s line; at the largest size the panel at least two and a half rows tall and each shown row's title inside its row.
  /// Returns the titles shown.
  @MainActor
  @discardableResult
  private func lookAtTheList(
    _ titles: [String], highlighted: String, largest: Bool, in app: XCUIApplication, _ name: String
  ) throws -> [String] {
    let panel = app.collectionViews["caretList"]
    let first = panel.cells.matching(NSPredicate(format: "label == %@", titles[0])).firstMatch
    XCTAssertTrue(first.waitForExistence(timeout: 5), "the list's first row \(titles[0]), \(name)")
    let others = panel.cells.matching(NSPredicate(format: "NOT (label IN %@)", titles)).firstMatch
    XCTAssertTrue(others.waitForNonExistence(timeout: 5), "the list holds only \(titles), \(name)")
    // The keyboard settled after the typing (the page may move under it), then the frames read.
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard settled, \(name)")
    let window = app.windows.firstMatch.frame
    let keyboardTop = app.keyboards.firstMatch.frame.minY
    let slashLine = app.focusedLine.frame
    let panelFrame = panel.frame
    XCTAssertTrue(window.contains(panelFrame), "the panel \(panelFrame) inside the window \(window), \(name)")
    // R21: 10 points kept from the window's side edges.
    XCTAssertTrue(
      panelFrame.minX >= window.minX + 10 - 0.5 && panelFrame.maxX <= window.maxX - 10 + 0.5,
      "the panel \(panelFrame) at least 10 points inside the window's sides \(window), \(name)")
    XCTAssertLessThanOrEqual(
      panelFrame.maxY, keyboardTop - 10, "the panel \(panelFrame) clear of the keyboard at \(keyboardTop), \(name)")
    XCTAssertTrue(
      panelFrame.minY >= slashLine.maxY + 10 || panelFrame.maxY <= slashLine.minY - 10,
      "the panel \(panelFrame) clear of the slash's line \(slashLine), \(name)")

    let shownRows = panel.cells.allElementsBoundByIndex
      .filter { panelFrame.insetBy(dx: -0.5, dy: -0.5).contains($0.frame) }
      .sorted { $0.frame.minY < $1.frame.minY }
    let shown = shownRows.map(\.label)
    XCTAssertGreaterThanOrEqual(shown.count, 2, "two rows at least wholly in the panel \(panelFrame), \(name)")
    XCTAssertEqual(shown, Array(titles.prefix(shown.count)), "the rows shown, top to bottom, \(name)")
    let lit = panel.cells.matching(NSPredicate(format: "label == %@", highlighted)).firstMatch
    XCTAssertTrue(lit.isSelected, "\(highlighted) highlighted, \(name)")
    if largest {
      let unit = try XCTUnwrap(shownRows.map(\.frame.height).min(), "a row's height, \(name)")
      XCTAssertGreaterThanOrEqual(
        panelFrame.height, 2.5 * unit - 0.5, "two and a half rows of \(unit) in the panel \(panelFrame), \(name)")
      for shownRow in shownRows {
        let title = shownRow.staticTexts[shownRow.label]
        XCTAssertTrue(title.exists, "\(shownRow.label)'s title drawn, \(name)")
        XCTAssertTrue(
          shownRow.frame.insetBy(dx: -0.5, dy: -0.5).contains(title.frame),
          "\(shownRow.label)'s title \(title.frame) whole in its row \(shownRow.frame), \(name)")
      }
    }
    print("the look \(name): panel \(panelFrame), the slash's line \(slashLine), keyboard top \(keyboardTop), "
      + "rows shown \(shown)")
    keepScreenshot(name)
    return shown
  }

  /// Ends the app once its change reached the server, and puts today's page back as the seed wrote it, for the next
  /// look.
  @MainActor
  private func putTheSeedBack(closing app: XCUIApplication) async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let seed = seed
    try await server.requireSoon("the look's change saved") {
      try await !server.document(of: page).utf8.elementsEqual(seed.utf8)
    }
    app.terminate()
    if try await !server.document(of: page).utf8.elementsEqual(seed.utf8) {
      try await server.requireSave(pageId: page, document: seed)
    }
    try await server.requireSoon("today's page as the seed wrote it") {
      try await server.document(of: page).utf8.elementsEqual(seed.utf8)
    }
  }

  @MainActor
  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
