import XCTest

/// Moving lines by the list's own drag (`native-phase-1.md` §19, slice 1f.1) by real touches, on the lines server
/// (`native/scripts/ui-test.sh`, port 3750): a long press on a line that does not hold the caret lifts it and a drop
/// moves it on the server, the keyboard down; a long press on a to-do's circle still opens its menu.
///
/// Each test reads today's page as the seed wrote it in `setUp` and has it put back when it ends (`LinesSeed.swift`);
/// a restore that does not land stops the class.
final class LinesUITests: XCTestCase, LinesSeedTests {
  private var seed = ""

  override func setUp() async throws {
    continueAfterFailure = false
    try await stopIfTheSeedChanged()
    seed = try await seedDocument()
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

  /// Whether `Long walk` is the line right before `Slept well` in the page's order.
  private static func walkBeforeSleep(_ lines: [SeededServer.Line]) -> Bool {
    guard let walk = lines.firstIndex(where: { $0.words == "Long walk" }),
      let slept = lines.firstIndex(where: { $0.words == "Slept well" })
    else { return false }
    return walk + 1 == slept
  }

  /// The caret in `Slept well`, the keyboard up; `Long walk` held and let go over the top quarter of `Slept well`: the
  /// server holds `Long walk` right before it, and the keyboard is down.
  @MainActor
  func testHoldingALineMovesIt() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let before = try await server.lines(of: page)
    let slept = try XCTUnwrap(before.firstIndex { $0.words == "Slept well" }, "the seed has Slept well")
    let walk = try XCTUnwrap(before.firstIndex { $0.words == "Long walk" }, "the seed has Long walk")
    XCTAssertLessThan(slept, walk, "not moved yet: Slept well comes first")
    XCTAssertFalse(Self.walkBeforeSleep(before), "not moved yet")

    let app = try openToday()
    let target = app.line("Slept well")
    bringOnScreen(target, in: app)
    target.tapAtTheEnd()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard up")
    XCTAssertTrue(app.focusedLine.waitForExistence(timeout: 5), "the caret in a line")
    XCTAssertEqual(app.focusedLine.value as? String, "Slept well")

    drag("Long walk", to: "Slept well", at: 0.25, in: app)

    try await server.waitForLines(of: page, timeout: 10, "Long walk right before Slept well") {
      Self.walkBeforeSleep($0)
    }
    XCTAssertEqual(app.keyboards.count, 0, "the keyboard stays down after the drop")
    app.terminate()
  }

  /// A long press on `Garden` let go without moving starts no drag: the system asks for the lift's items but begins no
  /// session and ends none. Nothing is held after it: `Tomatoes`, nested under `Garden`, is drawn in full (the list
  /// dims the rows that move with a lift), and a drag of another line after it moves only that line.
  @MainActor
  func testAStillPressLeavesNothingHeld() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let before = try await server.lines(of: page)
    XCTAssertFalse(Self.walkBeforeSleep(before), "not moved yet")
    let slept = try XCTUnwrap(before.firstIndex { $0.words == "Slept well" })
    let walk = try XCTUnwrap(before.firstIndex { $0.words == "Long walk" })
    var order = before.map(\.words)
    order.swapAt(slept, walk)
    let expected = order

    let app = try openToday()
    let garden = app.line("Garden")
    let tomatoes = app.line("Tomatoes")
    bringOnScreen(tomatoes, in: app)
    bringOnScreen(garden, in: app)
    XCTAssertLessThan(darkestInk(of: tomatoes), 100, "Tomatoes drawn in full before the press")

    garden.press(forDuration: 1.5)
    bringOnScreen(tomatoes, in: app)
    XCTAssertTrue(
      eventually(3) { self.darkestInk(of: tomatoes) < 100 },
      "Tomatoes drawn in full after the press (darkest ink \(darkestInk(of: tomatoes)))")

    drag("Long walk", to: "Slept well", at: 0.25, in: app)
    try await server.waitForLines(of: page, timeout: 10, "only Long walk moved, right before Slept well") {
      $0.map(\.words) == expected
    }
    app.terminate()
  }

  /// D70 and Correction 3: a press in the line that holds the caret, dragged onto the next line, lifts nothing: the
  /// lines stay in their order on the screen and on the server.
  @MainActor
  func testTheCaretsLineDoesNotLift() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let app = try openToday()
    let slept = app.line("Slept well")
    let walk = app.line("Long walk")
    bringOnScreen(slept, in: app)
    slept.tapAtTheEnd()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard up")
    XCTAssertEqual(app.focusedLine.value as? String, "Slept well", "the caret in Slept well")
    XCTAssertLessThan(slept.frame.minY, walk.frame.minY, "Slept well above Long walk")

    drag("Slept well", to: "Long walk", at: 0.75, in: app)
    XCTAssertTrue(slept.waitForExistence(timeout: 5), "Slept well is still a line")
    bringOnScreen(walk, in: app)
    XCTAssertLessThan(slept.frame.minY, walk.frame.minY, "still above Long walk on the screen")
    let stored = try await server.document(of: page)
    XCTAssertTrue(stored.utf8.elementsEqual(seed.utf8), "the server's page is the seed's")
    app.terminate()
  }

  /// D92: an events row (a guest, under `Events`) pressed and dragged onto `Slept well` lifts nothing.
  @MainActor
  func testAGuestDoesNotLift() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let app = try openToday()
    let guest = app.cells.matching(NSPredicate(format: "label == %@", "9:30 AM, Standup, in Notes")).firstMatch
    let slept = app.line("Slept well")
    let walk = app.line("Long walk")
    bringOnScreen(guest, in: app)
    bringOnScreen(slept, in: app)
    XCTAssertTrue(framed(guest, in: app) && framed(slept, in: app), "the events row and Slept well on screen")
    let lines = app.lines.map { $0.value as? String ?? "" }

    guest.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      .press(
        forDuration: 1.0, thenDragTo: slept.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)),
        withVelocity: 400, thenHoldForDuration: 0.5)
    XCTAssertTrue(walk.waitForExistence(timeout: 5), "Long walk is still a line")
    XCTAssertEqual(app.lines.map { $0.value as? String ?? "" }, lines, "the lines on the screen as they were")
    let stored = try await server.document(of: page)
    XCTAssertTrue(stored.utf8.elementsEqual(seed.utf8), "the server's page is the seed's")
    app.terminate()
  }

  /// A word selected in `Slept well` (the caret's line), pressed and dragged onto an events row. On this simulator the
  /// press does not start the text view's own text drag: the text view shows its loupe and moves the selection, and
  /// its edit menu shows. Whatever the text view does, the list moves no line: the page on the server is the seed's.
  @MainActor
  func testAPressOnSelectedWordsMovesNoLine() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let app = try openToday()
    let slept = app.line("Slept well")
    let guest = app.cells.matching(NSPredicate(format: "label == %@", "3:00 PM, Dentist, in Notes")).firstMatch
    bringOnScreen(guest, in: app)
    bringOnScreen(slept, in: app)
    slept.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).doubleTap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard up")
    XCTAssertTrue(eventually(5) { self.editMenuShows(in: app) }, "words selected: the edit menu")
    XCTAssertTrue(framed(guest, in: app) && framed(slept, in: app), "the events row and Slept well on screen")

    slept.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.5))
      .press(
        forDuration: 0.6, thenDragTo: guest.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
        withVelocity: 300, thenHoldForDuration: 1.0)
    XCTAssertEqual(slept.value as? String, "Slept well", "its words as they were")
    let stored = try await server.document(of: page)
    XCTAssertTrue(stored.utf8.elementsEqual(seed.utf8), "the server's page is the seed's")
    app.terminate()
  }

  /// Whether the text view's edit menu (`Copy` among its items) is shown.
  @MainActor
  private func editMenuShows(in app: XCUIApplication) -> Bool {
    app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Copy")).firstMatch.exists
  }

  /// Whether `holds` comes true within `seconds`.
  @MainActor
  private func eventually(_ seconds: TimeInterval, _ holds: @escaping () -> Bool) -> Bool {
    let check = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in holds() }, object: nil)
    return XCTWaiter.wait(for: [check], timeout: seconds) == .completed
  }

  /// The darkest ink in the element's picture on the screen (0 black, 255 white), by luma: a line's words drawn in
  /// full read near 0; dimmed to 0.35 on white they read about 165.
  @MainActor
  private func darkestInk(of element: XCUIElement) -> Int {
    guard let image = element.screenshot().image.cgImage else { return 255 }
    let width = image.width
    let height = image.height
    var pixels = [UInt8](repeating: 255, count: width * height * 4)
    let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
      guard
        let context = CGContext(
          data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else { return false }
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      return true
    }
    guard drawn else { return 255 }
    var darkest = 255
    for index in stride(from: 0, to: pixels.count, by: 4) {
      let red = Int(pixels[index])
      let green = Int(pixels[index + 1])
      let blue = Int(pixels[index + 2])
      darkest = min(darkest, (red * 299 + green * 587 + blue * 114) / 1000)
    }
    return darkest
  }

  /// A long press on `Hold my circle`'s circle opens its menu, not a lift; a tap outside puts it away; the server's page
  /// is the seed's.
  @MainActor
  func testHoldingTheCircleStillOpensTheMenu() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let app = try openToday()
    let item = app.buttons["Repeat…"]
    XCTAssertFalse(item.exists, "no menu yet")
    let circle = app.circle("Hold my circle")
    bringOnScreen(circle, in: app)

    circle.press(forDuration: 1.2)
    XCTAssertTrue(item.waitForExistence(timeout: 10), "the circle's menu holds Repeat…")

    // Put away as he would: a tap outside it, on the empty end of the day's header.
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.19)).tap()
    XCTAssertTrue(item.waitForNonExistence(timeout: 10), "the menu put away")
    let stored = try await server.document(of: page)
    XCTAssertTrue(stored.utf8.elementsEqual(seed.utf8), "the server's page is the seed's")
    app.terminate()
  }
}
