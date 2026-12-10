import Synchronization
import XCTest

/// Photographs the screen on a thread of its own while the test's press blocks, and keeps whether any shot held the line.
///
/// It shoots from the call to `finish()`, not in a fixed window: the press is reached only after the helper's own
/// queries (a second or ten, as long as the element tree is slow to answer), and a window timed from the call missed the
/// hold on a slower tree. The line is drawn only while a line is held, and a shot before the press holds none.
private final class HoldPhotographs: Sendable {
  let found = Mutex(false)
  private let stopped = Mutex(false)
  private let finished = DispatchSemaphore(value: 0)

  func start(edge: CGFloat, width: CGFloat) {
    Thread.detachNewThread { [self] in
      while !stopped.withLock({ $0 }) {
        let shot = XCUIScreen.main.screenshot().image
        if LinesUITests.hasTintedLine(in: shot, at: edge, width: width) { found.withLock { $0 = true } }
        Thread.sleep(forTimeInterval: 0.3)
      }
      finished.signal()
    }
  }

  func finish() {
    stopped.withLock { $0 = true }
    finished.wait()
  }
}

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

  /// D73: a drop says `Moved 'Long walk'` with `Undo`; `Undo`, tapped at once, puts the seed's order back on the server
  /// (`Slept well` before `Long walk`) and the notice goes.
  @MainActor
  func testUndoPutsTheMoveBack() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let before = try await server.lines(of: page)
    XCTAssertFalse(Self.walkBeforeSleep(before), "not moved yet")
    let heldBefore = try await server.workspace().workspace
    let revision = try XCTUnwrap(heldBefore["revision"] as? Int)

    let app = try openToday()
    let said = "Moved 'Long walk'"
    XCTAssertFalse(app.staticTexts[said].exists, "nothing said yet")
    drag("Long walk", to: "Slept well", at: 0.25, in: app)
    // The notice lives 8 seconds: Undo is tapped as soon as it is there, with nothing between.
    XCTAssertTrue(app.showsNotice(said, timeout: 10), "the notice")
    app.buttons["Undo"].tap()

    try await server.waitForLines(of: page, timeout: 10, "the seed's order: Slept well before Long walk") { lines in
      guard let slept = lines.firstIndex(where: { $0.words == "Slept well" }),
        let walk = lines.firstIndex(where: { $0.words == "Long walk" })
      else { return false }
      return slept < walk
    }
    XCTAssertTrue(app.staticTexts[said].waitForNonExistence(timeout: 10), "the notice gone")
    // Nothing of the move left on its way: the server took a save, and holds the seed's page byte for byte.
    let seed = seed
    try await server.requireSoon("a save taken, and the seed's page held") {
      let stored = try await server.workspace().workspace
      let now = stored["revision"] as? Int ?? revision
      guard now > revision else { return false }
      return try await server.document(of: page).utf8.elementsEqual(seed.utf8)
    }
    app.terminate()
  }

  /// The grip (Correction 2): no grip while no line holds the caret; the caret at the end of `Long walk` shows it, and
  /// the line's words keep their frame (the row neither grew nor moved); a press on the grip dragged to the top quarter
  /// of `Slept well` moves `Long walk` right before it on the server, the keyboard down.
  @MainActor
  func testTheGripMovesTheCaretsLine() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let before = try await server.lines(of: page)
    XCTAssertFalse(Self.walkBeforeSleep(before), "not moved yet")

    let app = try openToday()
    let handle = app.buttons["Drag current section or block"]
    XCTAssertFalse(handle.exists, "no grip yet: no line holds the caret")
    let slept = app.line("Slept well")
    let walk = app.line("Long walk")
    bringOnScreen(walk, in: app)
    bringOnScreen(slept, in: app)
    XCTAssertTrue(framed(walk, in: app) && framed(slept, in: app), "both rows on screen before the tap")
    // High on the screen, where the keyboard will not reach it: the list would scroll the caret's line into view and
    // move it for the keyboard, not for the grip.
    let top = app.navigationBars.firstMatch.frame.maxY
    let rise = walk.frame.minY - top - 120
    if rise > 0 {
      let list = app.collectionViews.firstMatch
      let start = list.coordinate(withNormalizedOffset: .zero)
        .withOffset(CGVector(dx: list.frame.width / 2, dy: walk.frame.minY - list.frame.minY))
      start.press(
        forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -rise)), withVelocity: .slow,
        thenHoldForDuration: 0.3)
    }
    var settled = walk.frame
    XCTAssertTrue(
      eventually(5) {
        defer { settled = walk.frame }
        return walk.frame == settled && walk.frame.minY < app.windows.firstMatch.frame.height * 0.45
      }, "Long walk high on the screen: \(walk.frame)")
    XCTAssertTrue(framed(slept, in: app), "Slept well on screen")
    let wordsBefore = walk.frame

    walk.tapAtTheEnd()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard up")
    XCTAssertTrue(eventually(5) { app.focusedLine.value as? String == "Long walk" }, "the caret in Long walk")
    XCTAssertTrue(handle.waitForExistence(timeout: 5), "the grip on the caret's line")
    XCTAssertTrue(
      eventually(5) { walk.frame == wordsBefore }, "Long walk's words where they were: \(walk.frame), \(wordsBefore)")
    XCTAssertTrue(framed(slept, in: app), "Slept well above the keyboard")

    handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      .press(
        forDuration: 0.6, thenDragTo: slept.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)),
        withVelocity: 400, thenHoldForDuration: 0.5)

    try await server.waitForLines(of: page, timeout: 10, "Long walk right before Slept well") {
      Self.walkBeforeSleep($0)
    }
    XCTAssertTrue(eventually(5) { app.keyboards.count == 0 }, "the keyboard down after the drop")
    app.terminate()
  }

  /// The drop line (D71) while a line is held over a landing: a long press on `Long walk` dragged to the top quarter of
  /// `Slept well` and held there shows a line in the tint along the top edge of `Slept well`; after the drop it is gone.
  /// The press blocks the test until the finger lifts, so the screen is photographed from a thread of its own meanwhile
  /// (the line is no accessibility element: VoiceOver must not read it, so it is looked for in the pixels).
  @MainActor
  func testTheDropLineShowsWhileALineIsHeldOverALanding() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let app = try openToday()
    let slept = app.line("Slept well")
    let walk = app.line("Long walk")
    bringOnScreen(walk, in: app)
    bringOnScreen(slept, in: app)
    XCTAssertTrue(framed(walk, in: app) && framed(slept, in: app), "both rows on screen before the press")
    let edge = slept.frame.minY
    let width = app.frame.width
    XCTAssertFalse(Self.hasTintedLine(in: XCUIScreen.main.screenshot().image, at: edge, width: width), "no line yet")

    // The press lasts 1 s, the drag about 1 s, then the finger holds still for 7 s: shots all the while.
    let photographs = HoldPhotographs()
    photographs.start(edge: edge, width: width)
    drag("Long walk", to: "Slept well", at: 0.25, holdingFor: 7, in: app)
    photographs.finish()
    XCTAssertTrue(photographs.found.withLock { $0 }, "a line in the tint along the top edge of Slept well while held")

    try await server.waitForLines(of: page, timeout: 10, "Long walk right before Slept well") {
      Self.walkBeforeSleep($0)
    }
    XCTAssertFalse(
      Self.hasTintedLine(in: XCUIScreen.main.screenshot().image, at: edge, width: width), "the line is gone after the drop")
    app.terminate()
  }

  /// Whether the image has a line in the tint (blue clearly above red, in the 24 points above `edge` and 4 below (the row's own edge lies above its text)) across
  /// half of the page's width: the text, the bullets and the white page are grey.
  nonisolated static func hasTintedLine(in image: UIImage, at edge: CGFloat, width: CGFloat) -> Bool {
    guard let cg = image.cgImage else { return false }
    let scale = CGFloat(cg.width) / width
    var pixels = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
    guard
      let context = CGContext(
        data: &pixels, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return false }
    context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
    let from = Int((width * 0.15) * scale), to = Int((width * 0.9) * scale)
    for row in Int((edge - 24) * scale)...Int((edge + 4) * scale) where row >= 0 && row < cg.height {
      var tinted = 0
      for column in from..<to {
        let at = (row * cg.width + column) * 4
        if Int(pixels[at + 2]) - Int(pixels[at]) >= 30 { tinted += 1 }
      }
      if tinted * 2 >= to - from { return true }
    }
    return false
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

  /// A word selected in `Slept well` (the caret's line), pressed and dragged onto an events row: the words stay in
  /// their line, and the page on the server is the seed's.
  ///
  /// The selection is read from the line's picture (the highlight's pale blue), not from the edit menu: a double tap
  /// whose first tap makes the line first responder selects the word but shows the menu only some of the time, so the
  /// caret is put in the line first, and the test waits for the highlight.
  ///
  /// This is a guard, not a test of `canHandle`: the text view's own text drag lifts (its preview leaves the line) but,
  /// driven by XCUITest's synthesized touch, its preview stays where it lifted and the drag is cancelled; the list's
  /// drop delegate is never asked, even with `canHandle` answering true for any local session (measured, a 0.6 s press
  /// to the events row and a 1.5 s press at 120 pt/s to the list's left margin). No sequence found makes the list see a
  /// text drag; `only_the_lists_own_lift_is_a_drop` pins `canHandle`, and with nothing held a drop moves nothing.
  @MainActor
  func testAPressOnSelectedWordsMovesNoLine() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let app = try openToday()
    let slept = app.line("Slept well")
    let guest = app.cells.matching(NSPredicate(format: "label == %@", "3:00 PM, Dentist, in Notes")).firstMatch
    bringOnScreen(guest, in: app)
    bringOnScreen(slept, in: app)
    // The caret first, so the double tap's first tap is not the one that makes the line first responder.
    slept.tapAtTheEnd()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard up")
    XCTAssertTrue(eventually(5) { app.focusedLine.value as? String == "Slept well" }, "the caret in Slept well")
    XCTAssertEqual(selectionHighlight(in: slept), 0, "no words selected yet")
    XCTAssertTrue(framed(guest, in: app) && framed(slept, in: app), "the events row and Slept well on screen")

    slept.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).doubleTap()
    XCTAssertTrue(
      eventually(5) { self.selectionHighlight(in: slept) > 500 },
      "a word selected (highlight \(selectionHighlight(in: slept)))")

    slept.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.5))
      .press(
        forDuration: 0.6, thenDragTo: guest.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
        withVelocity: 300, thenHoldForDuration: 1.0)
    XCTAssertTrue(
      eventually(5) { slept.value as? String == "Slept well" }, "its words as they were (\(slept.value ?? ""))")
    let stored = try await server.document(of: page)
    XCTAssertTrue(stored.utf8.elementsEqual(seed.utf8), "the server's page is the seed's")
    app.terminate()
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
    var darkest = 255
    for (red, green, blue) in shownColors(of: element) {
      darkest = min(darkest, (red * 299 + green * 587 + blue * 114) / 1000)
    }
    return darkest
  }

  /// How many points of the element's picture are the text view's selection highlight: a pale blue, about
  /// (210, 234, 252) on this simulator. The caret and the selection's handles are a saturated blue (about
  /// (0, 160, 250)) and do not count, so a caret alone reads 0 and a selected word reads thousands.
  @MainActor
  private func selectionHighlight(in element: XCUIElement) -> Int {
    shownColors(of: element).count { red, green, blue in
      (180...235).contains(red) && blue >= 240 && (15...60).contains(blue - red) && green >= red && green <= blue
    }
  }

  /// The colors of the element's picture on the screen, point by point (red, green, blue, 0 to 255).
  @MainActor
  private func shownColors(of element: XCUIElement) -> [(Int, Int, Int)] {
    guard let image = element.screenshot().image.cgImage else { return [] }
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
    guard drawn else { return [] }
    return stride(from: 0, to: pixels.count, by: 4).map {
      (Int(pixels[$0]), Int(pixels[$0 + 1]), Int(pixels[$0 + 2]))
    }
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
