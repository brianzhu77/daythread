import XCTest

/// The list at the caret (`native-phase-1.md` §19.5, slice 1f.2) by real touches, on the lines server
/// (`native/scripts/ui-test.sh`, port 3750): a `/` typed in a new line opens the panel at it, and a tap on a row picks
/// it, saved to the server, the keyboard kept.
///
/// Each test reads today's page as the seed wrote it in `setUp` and has it put back when it ends (`LinesSeed.swift`);
/// a restore that does not land stops the class.
final class SlashUITests: XCTestCase, LinesSeedTests {
  override func setUp() async throws {
    continueAfterFailure = false
    try await stopIfTheSeedChanged()
    let seed = try await seedDocument()
    restoreTheSeedWhenDone(seed)
  }

  @MainActor
  private func openToday() throws -> XCUIApplication {
    let app = XCUIApplication.daythread(server: try linesServer().base, store: Wrapper.storeName())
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
}
