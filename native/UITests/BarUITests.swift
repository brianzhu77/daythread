import XCTest

/// The formatting bar and the keys of slice 1f.4 (`native-phase-1.md` §19.7) by real touches and real keys, on the
/// lines server (`native/scripts/ui-test.sh`, port 3750).
///
/// Each test reads today's page as the seed wrote it in `setUp` and has it put back when it ends (`LinesSeed.swift`);
/// a restore that does not land stops the class.
final class BarUITests: XCTestCase, LinesSeedTests {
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

  /// The stored runs of the top-level line whose words are `words`, each as its text and its styles.
  private static func runs(of words: String, in document: String) throws -> [(text: String, styles: [String: Any])]? {
    let blocks = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(document.utf8)) as? [[String: Any]])
    func find(_ blocks: [[String: Any]]) -> [[String: Any]]? {
      for block in blocks {
        let content = block["content"] as? [[String: Any]] ?? []
        if content.compactMap({ $0["text"] as? String }).joined() == words { return content }
        if let found = find(block["children"] as? [[String: Any]] ?? []) { return found }
      }
      return nil
    }
    return find(blocks)?.map { ($0["text"] as? String ?? "", $0["styles"] as? [String: Any] ?? [:]) }
  }

  /// The words of the stored page's top-level lines, in order, each followed by its children's words in brackets
  /// when it has any.
  private static func outline(_ document: String) throws -> [String] {
    let blocks = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(document.utf8)) as? [[String: Any]])
    func words(_ block: [String: Any]) -> String {
      (block["content"] as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }.joined()
    }
    return blocks.map { block in
      let children = block["children"] as? [[String: Any]] ?? []
      return children.isEmpty ? words(block) : "\(words(block))[\(children.map(words).joined(separator: ","))]"
    }
  }

  /// The stored page's top-level lines, in order: each line's type, its heading level (0 for none) and its words.
  private static func topLines(_ document: String) throws -> [String] {
    let blocks = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(document.utf8)) as? [[String: Any]])
    return blocks.map { block in
      let words = (block["content"] as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }.joined()
      let level = (block["props"] as? [String: Any])?["level"] as? Int ?? 0
      return "\(block["type"] as? String ?? "") \(level) \(words)"
    }
  }

  /// Waits up to `timeout` seconds for the element's `isEnabled` to be `enabled`.
  @MainActor
  private func waitUntil(_ element: XCUIElement, isEnabled enabled: Bool, timeout: TimeInterval = 5) -> Bool {
    let expectation = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "isEnabled == %@", NSNumber(value: enabled)), object: element)
    return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
  }

  /// The caret at the end of the line with `words`, the keyboard up and settled, English.
  @MainActor
  private func caret(atTheEndOf words: String, in app: XCUIApplication) {
    let found = app.line(words)
    bringOnScreen(found, in: app)
    // With the keyboard up the line may lie under the bar, where a tap at its end would land on `Hide keyboard`: the
    // page is dragged up until the line is clear of the bar, or the page goes no further.
    let shownBar = app.toolbars.firstMatch
    for _ in 0..<5 where shownBar.exists && found.frame.maxY > shownBar.frame.minY - 8 {
      let before = found.frame.minY
      let start = app.collectionViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
      start.press(
        forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -120)), withVelocity: .slow,
        thenHoldForDuration: 0.1)
      if found.frame.minY >= before - 1 { break }
    }
    if shownBar.exists {
      XCTAssertLessThanOrEqual(
        found.frame.maxY, shownBar.frame.minY, "\(words) at \(found.frame) not clear of the bar at \(shownBar.frame)")
    }
    found.tapAtTheEnd()
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard up and settled")
    XCTAssertTrue(app.focusedLine.waitForValue(words, timeout: 5), "the caret in \(words)")
  }

  /// The caret in `Slept well`: `Indent` is off (nothing above it to nest under); at the end of `Long walk` it is on.
  /// A tap on it nests `Long walk` under `Slept well` on the server; a tap on `Outdent` puts it back at the top level,
  /// after `Slept well`.
  @MainActor
  func testIndentAndOutdent() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let seeded = try Self.outline(try await server.document(of: page))
    let slept = try XCTUnwrap(seeded.firstIndex(of: "Slept well"), "the seed: Slept well at the top level")
    XCTAssertEqual(
      seeded.dropFirst(slept + 1).first, "Long walk", "the seed: Long walk right after Slept well")

    let app = try openToday()
    caret(atTheEndOf: "Slept well", in: app)
    let indent = app.toolbars.buttons["Indent"]
    let outdent = app.toolbars.buttons["Outdent"]
    XCTAssertTrue(indent.waitForExistence(timeout: 5), "the bar's Indent")
    XCTAssertTrue(waitUntil(indent, isEnabled: false), "Indent on in Slept well")

    caret(atTheEndOf: "Long walk", in: app)
    XCTAssertTrue(waitUntil(indent, isEnabled: true), "Indent off at the end of Long walk")
    // Before the touch: Long walk is not nested on the server.
    let before = try Self.outline(try await server.document(of: page))
    XCTAssertTrue(before.contains("Slept well") && before.contains("Long walk"), "Long walk nested before the touch")

    indent.tap()

    try await server.requireSoon("Long walk under Slept well") {
      try Self.outline(try await server.document(of: page)).contains("Slept well[Long walk]")
    }
    XCTAssertTrue(waitUntil(outdent, isEnabled: true), "Outdent off in the nested Long walk")

    outdent.tap()

    try await server.requireSoon("Long walk back at the top level, after Slept well") {
      let lines = try Self.outline(try await server.document(of: page))
      guard let at = lines.firstIndex(of: "Slept well"), at + 1 < lines.count else { return false }
      return lines[at + 1] == "Long walk"
    }
    XCTAssertEqual(app.keyboards.count, 1, "the line keeps the keyboard")
  }

  /// `s` typed at the end of `Long walk`: the server holds `Long walks`; `Undo` puts `Long walk` back there, `Redo`
  /// `Long walks` again.
  @MainActor
  func testUndoAndRedo() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let app = try openToday()
    caret(atTheEndOf: "Long walk", in: app)
    app.useKeyboard(.english)
    let undo = app.toolbars.buttons["Undo"]
    let redo = app.toolbars.buttons["Redo"]
    XCTAssertTrue(undo.waitForExistence(timeout: 5), "the bar's Undo")
    XCTAssertTrue(waitUntil(undo, isEnabled: false), "Undo on with nothing typed")

    app.focusedLine.typeText("s")
    try await server.requireSoon("Long walks") {
      try Self.outline(try await server.document(of: page)).contains("Long walks")
    }
    XCTAssertTrue(waitUntil(undo, isEnabled: true), "Undo off after s typed")

    undo.tap()

    try await server.requireSoon("Long walk again") {
      let lines = try Self.outline(try await server.document(of: page))
      return lines.contains("Long walk") && !lines.contains("Long walks")
    }
    XCTAssertTrue(waitUntil(redo, isEnabled: true), "Redo off after the undo")

    redo.tap()

    try await server.requireSoon("Long walks after the redo") {
      try Self.outline(try await server.document(of: page)).contains("Long walks")
    }
  }

  /// The keyboard up and settled at the end of `Long walk`; `Hide keyboard` puts it away.
  @MainActor
  func testHideKeyboard() async throws {
    let app = try openToday()
    caret(atTheEndOf: "Long walk", in: app)
    let hide = app.toolbars.buttons["Hide keyboard"]
    XCTAssertTrue(hide.waitForExistence(timeout: 5), "the bar's Hide keyboard")
    XCTAssertTrue(app.keyboards.firstMatch.exists, "no keyboard before the touch")

    hide.tap()

    XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard still up")
    XCTAssertTrue(app.toolbars.buttons["Hide keyboard"].waitForNonExistence(timeout: 5), "the bar still shown")
  }

  /// The keyboard up at the end of `Long walk`, at the default text size: the bar fits the screen
  /// (`assertTheBarFits`). A screenshot named `the bar` is kept.
  @MainActor
  func testTheBarFitsTheScreen() async throws {
    try assertTheBarFits(arguments: [], "the bar")
  }

  /// The same at the largest text size (the app's launch argument): the bar keeps its default size there, and the
  /// system's large-content viewer enlarges an item on a long press. A screenshot named `the bar, largest` is kept.
  @MainActor
  func testTheBarFitsTheScreenAtTheLargestSize() async throws {
    try assertTheBarFits(
      arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"], "the bar, largest")
  }

  /// The caret at the end of `Long walk`: the bar's seven buttons, in their order, each inside the window with at least
  /// 9 points to its sides (a glass capsule reaches 5 points past its outer buttons, measured: so each capsule is 4
  /// points clear), none over another, none under 38 by 38 (the system's own size), the bar above the keyboard.
  @MainActor
  private func assertTheBarFits(arguments: [String], _ name: String) throws {
    let app = try openToday(arguments: arguments)
    caret(atTheEndOf: "Long walk", in: app)
    let toolbar = app.toolbars.firstMatch
    XCTAssertTrue(toolbar.buttons["Hide keyboard"].waitForExistence(timeout: 5), "the bar's Hide keyboard")
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard settled")
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = name
    shot.lifetime = .keepAlways
    add(shot)

    let window = app.windows.firstMatch.frame
    let labels = ["Line style", "Insert block", "Outdent", "Indent", "Undo", "Redo", "Hide keyboard"]
    let frames = labels.map { toolbar.buttons[$0].frame }
    let shown = zip(labels, frames).map { "\($0) \($1)" }.joined(separator: "; ")
    XCTAssertEqual(frames, frames.sorted { $0.minX < $1.minX }, "the buttons out of order: \(shown)")
    for (label, frame) in zip(labels, frames) {
      XCTAssertGreaterThanOrEqual(
        frame.minX, window.minX + 9, "\(label) at \(frame) within 9 of the window's left (bar \(toolbar.frame): \(shown))")
      XCTAssertLessThanOrEqual(
        frame.maxX, window.maxX - 9, "\(label) at \(frame) within 9 of the window's right (bar \(toolbar.frame): \(shown))")
      XCTAssertTrue(frame.width >= 38 - 0.01 && frame.height >= 38 - 0.01, "\(label) at \(frame) under 38 by 38")
    }
    for (one, next) in zip(frames, frames.dropFirst()) {
      XCTAssertLessThanOrEqual(one.maxX, next.minX, "buttons over each other: \(shown)")
    }
    XCTAssertLessThanOrEqual(
      toolbar.frame.maxY, app.keyboards.firstMatch.frame.minY + 0.5, "the bar \(toolbar.frame) not above the keyboard")
  }

  /// `Slept well` near the top of the screen, Return at its end, `/` typed: the `/` list's panel opens below the new
  /// line, as tall as the room down to the keyboard's top allows, and lies inside the window and at least 10 points
  /// above the bar (the keyboard's top counts the bar, `native-phase-1.md:5263`).
  @MainActor
  func testTheSlashListStandsAboveTheBar() async throws {
    let app = try openToday()
    bringNearTheTop(app.line("Slept well"), in: app)
    caret(atTheEndOf: "Slept well", in: app)
    app.useKeyboard(.english)
    app.focusedLine.typeText("\n")
    let panel = app.collectionViews["caretList"]
    XCTAssertFalse(panel.exists && panel.cells.count > 0, "the list open before the /")

    app.focusedLine.typeText("/")

    XCTAssertTrue(panel.cells.staticTexts["Heading 2"].waitForExistence(timeout: 5), "the list's Heading 2 row")
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard settled after typing")
    let toolbar = app.toolbars.firstMatch
    XCTAssertTrue(toolbar.buttons["Indent"].exists, "the bar shown with the list")
    let window = app.windows.firstMatch.frame
    let barTop = toolbar.frame.minY
    let panelFrame = panel.frame
    XCTAssertTrue(window.contains(panelFrame), "the panel \(panelFrame) inside the window \(window)")
    XCTAssertGreaterThan(panelFrame.minY, app.focusedLine.frame.maxY, "the panel \(panelFrame) not below the new line")
    XCTAssertLessThanOrEqual(panelFrame.maxY, barTop - 10, "the panel \(panelFrame) clear of the bar at \(barTop)")
  }

  /// The caret at the end of `Long walk`, a top-level bullet: `Line style` opens Aa's menu, and its `Heading 2` makes the
  /// server's line a heading of level 2 with its words kept.
  @MainActor
  func testAaTurnsALineIntoAHeading() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let seeded = try Self.topLines(try await server.document(of: page))
    XCTAssertTrue(seeded.contains("bulletListItem 0 Long walk"), "the seed: Long walk a top-level bullet")

    let app = try openToday()
    caret(atTheEndOf: "Long walk", in: app)
    let aa = app.toolbars.buttons["Line style"]
    XCTAssertTrue(aa.waitForExistence(timeout: 5), "the bar's Line style")
    XCTAssertTrue(waitUntil(aa, isEnabled: true), "Line style off in Long walk")

    aa.tap()

    let heading = app.buttons["Heading 2"]
    XCTAssertTrue(heading.waitForExistence(timeout: 5), "Aa's menu shows no Heading 2")
    // Before the touch: the server's line is still the bullet.
    let before = try Self.topLines(try await server.document(of: page))
    XCTAssertTrue(before.contains("bulletListItem 0 Long walk"), "Long walk not a bullet before the touch: \(before)")

    heading.tap()

    try await server.requireSoon("Long walk a heading of level 2") {
      try Self.topLines(try await server.document(of: page)).contains("heading 2 Long walk")
    }
    let after = try Self.topLines(try await server.document(of: page))
    XCTAssertFalse(after.contains("bulletListItem 0 Long walk"), "the bullet kept beside the heading: \(after)")
  }

  /// The caret at the end of `Long walk`: `Insert block` opens the `/` list with nothing typed in the line; a tap on its
  /// `Heading 2` row puts an empty heading line right after `Long walk` on the server, `Long walk` unchanged.
  @MainActor
  func testPlusOpensTheSlashList() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let seeded = try Self.topLines(try await server.document(of: page))
    let walk = try XCTUnwrap(seeded.firstIndex(of: "bulletListItem 0 Long walk"), "the seed: Long walk a bullet")

    let app = try openToday()
    caret(atTheEndOf: "Long walk", in: app)
    let plus = app.toolbars.buttons["Insert block"]
    XCTAssertTrue(plus.waitForExistence(timeout: 5), "the bar's Insert block")
    XCTAssertTrue(waitUntil(plus, isEnabled: true), "Insert block off in Long walk")
    let panel = app.collectionViews["caretList"]
    // Before the touch: no list.
    XCTAssertFalse(panel.exists && panel.cells.count > 0, "the list open before the touch")

    plus.tap()

    let headingRow = panel.cells.matching(NSPredicate(format: "label == %@", "Heading 2")).firstMatch
    XCTAssertTrue(panel.cells.staticTexts["Heading 2"].waitForExistence(timeout: 5), "the list's Heading 2 row")
    XCTAssertEqual(app.focusedLine.value as? String, "Long walk", "Insert block wrote in the line")
    let panelFrame = panel.frame
    for _ in 0..<5 where !panelFrame.contains(headingRow.frame) {
      let middle = panel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      middle.press(
        forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: -52)), withVelocity: .slow,
        thenHoldForDuration: 0.1)
    }
    XCTAssertTrue(
      panelFrame.contains(headingRow.frame), "the row \(headingRow.frame) wholly inside the panel \(panelFrame)")

    headingRow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

    try await server.requireSoon("an empty heading right after Long walk") {
      let lines = try Self.topLines(try await server.document(of: page))
      guard let at = lines.firstIndex(of: "bulletListItem 0 Long walk"), at + 1 < lines.count else { return false }
      return lines[at + 1] == "heading 2 "
    }
    var wanted = seeded
    wanted.insert("heading 2 ", at: walk + 1)
    let stored = try Self.topLines(try await server.document(of: page))
    XCTAssertEqual(stored, wanted)
  }

  // MARK: The looks, on request

  private static let sevenLabels = ["Line style", "Insert block", "Outdent", "Indent", "Undo", "Redo", "Hide keyboard"]

  /// The bar on the real screen, kept as screenshots for a person to judge (on request:
  /// `TEST_RUNNER_DAYTHREAD_BAR_LOOKS=1`), at the default and the largest text size (the app's launch argument), light
  /// and dark (`XCUIDevice`, put back to light in a synchronous teardown, pass or fail). Each look is a fresh launch
  /// with the caret at the end of `Long walk`, nothing written: the bar alone; Aa's menu open on it (`Bullet`
  /// checked, the only one); the `/` list from `+`. Each asserts the seven labels in order, the toolbar inside the
  /// window and above the keyboard, and the list's panel inside the window and at least 10 points above the bar.
  @MainActor
  func testTheBarLooks() async throws {
    guard ProcessInfo.processInfo.environment["DAYTHREAD_BAR_LOOKS"] == "1" else {
      throw XCTSkip("on request: TEST_RUNNER_DAYTHREAD_BAR_LOOKS=1")
    }
    addTeardownBlock { XCUIDevice.shared.appearance = .light }
    for largest in [false, true] {
      for dark in [false, true] {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        try lookAtTheBar(largest: largest, dark: dark)
      }
    }
  }

  @MainActor
  private func lookAtTheBar(largest: Bool, dark: Bool) throws {
    let named = "\(largest ? "largest" : "default")-\(dark ? "dark" : "light")"
    let arguments =
      largest ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : []

    var app = try openToday(arguments: arguments)
    caret(atTheEndOf: "Long walk", in: app)
    try checkTheBar(in: app, "bar-\(named)")
    app.terminate()

    app = try openToday(arguments: arguments)
    caret(atTheEndOf: "Long walk", in: app)
    let aa = app.toolbars.buttons["Line style"]
    XCTAssertTrue(waitUntil(aa, isEnabled: true), "Line style off in Long walk, \(named)")
    aa.tap()
    XCTAssertTrue(app.buttons["Body"].waitForExistence(timeout: 5), "Aa's menu shows no Body, \(named)")
    // The system lists a menu that opens upwards from its last item, so `Body` stands nearest the bar and `Quote` at
    // the top. At the largest size the menu is taller than the screen and opens scrolled to `Body`: the items it draws
    // are a run of that order ending at `Body`, and `Bullet` is checked wherever it is drawn. (A swipe on the menu
    // began on the keyboard and closed it: it is not scrolled.)
    let styles = ["Body", "Heading 1", "Heading 2", "Heading 3", "Bullet", "Numbered", "To-do", "Quote"]
    let drawn = styles.filter { app.buttons[$0].exists }
    let fromTheBar = drawn.sorted { app.buttons[$0].frame.minY > app.buttons[$1].frame.minY }
    XCTAssertEqual(fromTheBar, Array(styles.prefix(drawn.count)), "Aa's menu's items from the bar up, \(named)")
    if largest {
      XCTAssertGreaterThanOrEqual(drawn.count, 2, "Aa's menu draws \(drawn), \(named)")
    } else {
      XCTAssertEqual(drawn, styles, "Aa's menu draws \(drawn), \(named)")
    }
    if drawn.contains("Bullet") {
      XCTAssertTrue(app.buttons["Bullet"].isSelected, "Bullet not checked in Aa's menu, \(named)")
    }
    for other in drawn where other != "Bullet" {
      XCTAssertFalse(app.buttons[other].isSelected, "\(other) checked in Aa's menu, \(named)")
    }
    let order = drawn.map { "\($0) \(app.buttons[$0].frame)" }.joined(separator: ", ")
    print("the look aa-menu-\(named): items at \(order)")
    // The menu open: the `[Aa +]` capsule is not drawn, but XCUI still lists its two buttons in the toolbar.
    try checkTheBar(in: app, "aa-menu-\(named)")
    app.terminate()

    app = try openToday(arguments: arguments)
    caret(atTheEndOf: "Long walk", in: app)
    let plus = app.toolbars.buttons["Insert block"]
    XCTAssertTrue(waitUntil(plus, isEnabled: true), "Insert block off in Long walk, \(named)")
    plus.tap()
    let panel = app.collectionViews["caretList"]
    XCTAssertTrue(panel.cells.staticTexts["Task"].waitForExistence(timeout: 5), "the list's Task row, \(named)")
    let barFrame = try checkTheBar(in: app, "plus-list-\(named)")
    let panelFrame = panel.frame
    XCTAssertTrue(
      app.windows.firstMatch.frame.contains(panelFrame), "the panel \(panelFrame) outside the window, \(named)")
    XCTAssertLessThanOrEqual(
      panelFrame.maxY, barFrame.minY - 10, "the panel \(panelFrame) not 10 above the bar \(barFrame), \(named)")
    app.terminate()
  }

  /// The keyboard settled, the bar's seven buttons in their order, the toolbar inside the window and above the
  /// keyboard; a screenshot named `name` kept. Returns the toolbar's frame.
  @MainActor
  @discardableResult
  private func checkTheBar(in app: XCUIApplication, _ name: String) throws -> CGRect {
    let toolbar = app.toolbars.firstMatch
    XCTAssertTrue(toolbar.waitForExistence(timeout: 5), "no bar, \(name)")
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard settled, \(name)")
    let shownLabels = toolbar.buttons.allElementsBoundByIndex.sorted { $0.frame.minX < $1.frame.minX }.map(\.label)
    print("the look \(name): XCUI lists \(shownLabels)")
    XCTAssertEqual(shownLabels, Self.sevenLabels, "the bar's buttons, \(name)")
    let window = app.windows.firstMatch.frame
    let barFrame = toolbar.frame
    let keyboardTop = app.keyboards.firstMatch.frame.minY
    XCTAssertTrue(window.contains(barFrame), "the bar \(barFrame) outside the window \(window), \(name)")
    XCTAssertLessThanOrEqual(barFrame.maxY, keyboardTop + 0.5, "the bar \(barFrame) not above the keyboard, \(name)")
    let buttons = Self.sevenLabels.map { "\($0) \(toolbar.buttons[$0].frame)" }.joined(separator: "; ")
    print("the look \(name): bar \(barFrame), keyboard top \(keyboardTop), \(buttons)")
    keepScreenshot(name)
    return barFrame
  }

  @MainActor
  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  /// A double tap on `walk` in `Long walk` selects it; ⌘B, a real key with the software keyboard up, reaches the
  /// line's own bold (the system's `toggleBoldface(_:)`, overridden), and the server's line holds `walk` bold.
  @MainActor
  func testCommandBMakesTheSelectionBold() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let seeded = try await server.document(of: page)
    let seedRuns = try XCTUnwrap(try Self.runs(of: "Long walk", in: seeded))
    XCTAssertFalse(seedRuns.contains { $0.styles["bold"] as? Bool == true }, "the seed: no bold run in Long walk")

    let app = try openToday()
    let walk = app.line("Long walk")
    bringOnScreen(walk, in: app)
    walk.tapAtTheEnd()
    XCTAssertTrue(app.waitForTheKeyboardToSettle(), "the keyboard up and settled")
    app.useKeyboard(.english)
    let line = app.focusedLine
    XCTAssertTrue(line.waitForValue("Long walk", timeout: 5), "the caret in Long walk")
    // `walk` begins after `Long ` (about 40 points at the default size): the double tap lands inside it.
    line.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 58, dy: line.frame.height / 2)).doubleTap()

    // The double tap selected words: the edit menu offers Cut, which it offers only over a selection.
    XCTAssertTrue(app.menuItems["Cut"].waitForExistence(timeout: 5), "no selection after the double tap on walk")

    // Before the key: the server's line holds no bold run.
    let held = try await server.document(of: page)
    let before = try XCTUnwrap(try Self.runs(of: "Long walk", in: held))
    XCTAssertFalse(before.contains { $0.styles["bold"] as? Bool == true }, "a bold run before the key")

    app.focusedLine.typeKey("b", modifierFlags: .command)

    try await server.requireSoon("walk bold on the server") {
      let document = try await server.document(of: page)
      guard let runs = try Self.runs(of: "Long walk", in: document) else { return false }
      return runs.contains { $0.text == "walk" && $0.styles["bold"] as? Bool == true }
    }
    let saved = try await server.document(of: page)
    let stored = try XCTUnwrap(try Self.runs(of: "Long walk", in: saved))
    XCTAssertEqual(stored.map(\.text), ["Long ", "walk"])
    XCTAssertEqual(app.keyboards.count, 1, "the line keeps the keyboard")
  }
}
