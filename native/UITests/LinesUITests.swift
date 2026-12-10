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

/// Photographs the screen on a thread of its own while the test's press blocks, keeping each shot with its time, so the
/// shots of the hold (the last seconds before the finger lifts) can be told from those of the helper's own queries
/// before the press, whose length is not known.
private final class HoldCamera: Sendable {
  private let shots = Mutex<[(taken: Date, png: Data)]>([])
  private let stopped = Mutex(false)
  private let finished = DispatchSemaphore(value: 0)

  func start() {
    Thread.detachNewThread { [self] in
      while !stopped.withLock({ $0 }) {
        let taken = Date()
        let png = XCUIScreen.main.screenshot().pngRepresentation
        shots.withLock { $0.append((taken, png)) }
        Thread.sleep(forTimeInterval: 0.25)
      }
      finished.signal()
    }
  }

  /// Stops, right after the press returned, and answers up to `count` shots spread over the hold: taken from a second
  /// after the finger came to rest (`hold` seconds before now) to most of a second before it lifted.
  func finish(holdOf hold: TimeInterval, count: Int) -> [Data] {
    let lifted = Date()
    stopped.withLock { $0 = true }
    finished.wait()
    let held = shots.withLock { taken in
      taken.filter {
        $0.taken >= lifted.addingTimeInterval(1.0 - hold) && $0.taken <= lifted.addingTimeInterval(-0.8)
      }
    }
    guard held.count > count else { return held.map(\.png) }
    return (0..<count).map { held[$0 * (held.count - 1) / max(count - 1, 1)].png }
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
  private func openToday(arguments: [String] = []) throws -> XCUIApplication {
    let app = XCUIApplication.daythread(server: try linesServer().base, store: Wrapper.storeName())
    app.launchArguments += arguments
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
    XCTAssertEqual(walk.frame, wordsBefore, "Long walk's words where they were before the tap")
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

  /// A heading moves with its section (`sectionRange`): `Notes` let go over the top quarter of `Events` takes every
  /// line up to the next heading with it, their nesting kept.
  @MainActor
  func testHoldingAHeadingMovesItsSection() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let wanted = [
      "TODO", "Pack the bags", "Hold my circle", "Notes", "Garden", "Kitchen", "Standup …", "Dentist …", "Events", "",
      "Good Stuffs", "Slept well", "Long walk",
    ]
    let before = try await Self.outline(of: page, on: server)
    XCTAssertFalse(Self.reads(before, wanted), "not moved yet: \(before)")

    let app = try openToday()
    // From the page's top, scrolled only as far as `Notes` needs: `Events` is then held low on the screen, away from the
    // list's top edge, where the system scrolls the list up under a still finger.
    app.scrollToTheTop()
    let notes = app.line("Notes"), events = app.line("Events")
    let list = app.collectionViews.firstMatch
    for _ in 0..<12 where !framed(notes, in: app) {
      let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
      start.press(
        forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -60)), withVelocity: .slow,
        thenHoldForDuration: 0.1)
    }
    XCTAssertTrue(
      framed(notes, in: app) && framed(events, in: app),
      "both on screen: Notes \(notes.frame), Events \(events.frame)")
    drag("Notes", to: "Events", at: 0.25, in: app)

    try await Self.waitForOutline(of: page, on: server, "Notes' section right before Events") {
      Self.reads($0, wanted)
    }
    let after = try await Self.outline(of: page, on: server)
    XCTAssertEqual(Self.find("Garden", in: after)?.children.map(\.words), ["Tomatoes", "Basil"], "Garden's lines kept")
    XCTAssertEqual(Self.find("Kitchen", in: after)?.children.map(\.words), ["Fix the tap"], "Kitchen's line kept")
    app.terminate()
  }

  /// Let go below the middle of a line with lines nested under it is above the first of them (`dropAt`): `Long walk`
  /// over the bottom quarter of `Garden` becomes Garden's first nested line.
  @MainActor
  func testDroppingBelowALineWithChildrenNestsItFirst() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let before = try await Self.outline(of: page, on: server)
    XCTAssertEqual(
      Self.find("Garden", in: before)?.children.map(\.words), ["Tomatoes", "Basil"], "not moved yet: \(before)")

    let app = try openToday()
    drag("Long walk", to: "Garden", at: 0.75, in: app)

    try await Self.waitForOutline(of: page, on: server, "Long walk Garden's first nested line") {
      Self.find("Garden", in: $0)?.children.map(\.words) == ["Long walk", "Tomatoes", "Basil"]
    }
    let after = try await Self.outline(of: page, on: server)
    XCTAssertFalse(after.contains { $0.words == "Long walk" }, "Long walk no longer at the top level: \(after)")
    app.terminate()
  }

  /// A line moves with the lines nested under it, to the depth of the line it lands after: `Kitchen` over the bottom
  /// quarter of `Cherry tomatoes` (depth 2, nothing nested) lands after it, under `Tomatoes`, with `Fix the tap`.
  @MainActor
  func testALineMovesWithItsChildrenToADepth() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let before = try await Self.outline(of: page, on: server)
    XCTAssertEqual(
      Self.find("Tomatoes", in: before)?.children.map(\.words), ["Cherry tomatoes"], "not moved yet: \(before)")

    let app = try openToday()
    drag("Kitchen", to: "Cherry tomatoes", at: 0.75, in: app)

    try await Self.waitForOutline(of: page, on: server, "Kitchen after Cherry tomatoes, under Tomatoes") {
      Self.find("Tomatoes", in: $0)?.children.map(\.words) == ["Cherry tomatoes", "Kitchen"]
    }
    let after = try await Self.outline(of: page, on: server)
    XCTAssertEqual(Self.find("Kitchen", in: after)?.children.map(\.words), ["Fix the tap"], "Fix the tap moved with it")
    XCTAssertFalse(after.contains { $0.words == "Kitchen" }, "Kitchen no longer at the top level: \(after)")
    app.terminate()
  }

  /// D92: an events row is no landing of its own; a line let go between a line and its guests lands after the line.
  /// The events rows stand after the `Events` heading (`DayGuests`: `.after(lineID:)` the heading), above its empty
  /// line, which stays a row: `Slept well` over the middle of `Standup`'s row lands right after `Events`, before that
  /// empty line. Both events rows are still drawn.
  @MainActor
  func testADropOnAGuestLandsAfterItsLine() async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let landed: @Sendable ([Outline]) -> Bool = { blocks in
      guard let slept = blocks.firstIndex(where: { $0.words == "Slept well" }), slept >= 1,
        slept + 2 < blocks.count
      else { return false }
      return blocks[slept - 1].words == "Events" && blocks[slept + 1].words == ""
        && blocks[slept + 2].words == "Good Stuffs"
    }
    let before = try await Self.outline(of: page, on: server)
    XCTAssertFalse(landed(before), "not moved yet: \(before)")

    let app = try openToday()
    let standup = app.cells.matching(NSPredicate(format: "label == %@", "9:30 AM, Standup, in Notes")).firstMatch
    let dentist = app.cells.matching(NSPredicate(format: "label == %@", "3:00 PM, Dentist, in Notes")).firstMatch
    let slept = app.line("Slept well")
    // The page at its top, so the events row is not held near the list's top edge, where the system scrolls the list.
    app.scrollToTheTop()
    XCTAssertTrue(framed(standup, in: app) && framed(slept, in: app), "the events row and Slept well on screen")

    slept.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      .press(
        forDuration: 1.0, thenDragTo: standup.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
        withVelocity: 400, thenHoldForDuration: 0.5)

    try await Self.waitForOutline(
      of: page, on: server, "Slept well right after Events, before its empty line", until: landed)
    for row in [standup, dentist] {
      bringOnScreen(row, in: app)
      XCTAssertTrue(framed(row, in: app), "\(row) still drawn")
    }
    app.terminate()
  }

  /// A line of the page as the server stores it, with the lines nested under it.
  struct Outline: Sendable, CustomStringConvertible {
    let words: String
    let children: [Outline]
    var description: String { children.isEmpty ? "\"\(words)\"" : "\"\(words)\" \(children)" }
  }

  /// The page's outline as the server stores it: each block's words (its text runs; a chip has none) and its nested
  /// blocks.
  static func outline(of page: String, on server: SeededServer) async throws -> [Outline] {
    let document = try await server.document(of: page)
    let blocks = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(document.utf8)) as? [[String: Any]])
    return outline(blocks)
  }

  private static func outline(_ blocks: [[String: Any]]) -> [Outline] {
    blocks.map { block in
      let runs = block["content"] as? [[String: Any]] ?? []
      return Outline(
        words: runs.compactMap { $0["text"] as? String }.joined(),
        children: outline(block["children"] as? [[String: Any]] ?? []))
    }
  }

  /// The first line with these words, at any depth.
  static func find(_ words: String, in blocks: [Outline]) -> Outline? {
    for block in blocks {
      if block.words == words { return block }
      if let found = find(words, in: block.children) { return found }
    }
    return nil
  }

  /// Whether the top-level lines read `wanted`, in order; a wanted line ending in ` …` (a line with a chip) is read by
  /// the words before it.
  static func reads(_ blocks: [Outline], _ wanted: [String]) -> Bool {
    guard blocks.count == wanted.count else { return false }
    return zip(blocks, wanted).allSatisfy { block, words in
      words.hasSuffix(" …") ? block.words.hasPrefix(String(words.dropLast(2))) : block.words == words
    }
  }

  /// Waits up to 10 seconds for the server's outline of the page to satisfy `condition`, reading it every 200 ms;
  /// fails with the last outline read.
  private static func waitForOutline(
    of page: String, on server: SeededServer, _ what: String, file: StaticString = #filePath, line: UInt = #line,
    until condition: @Sendable ([Outline]) -> Bool
  ) async throws {
    let deadline = Date().addingTimeInterval(10)
    var last: [Outline] = []
    repeat {
      last = try await Self.outline(of: page, on: server)
      if condition(last) { return }
      try await Task.sleep(nanoseconds: 200_000_000)
    } while Date() < deadline
    XCTFail("the server's page, after 10 s, not \(what): \(last)", file: file, line: line)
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

  // MARK: The looks, on request

  /// The looks of moving lines on the real screen, kept as screenshots for a person to judge (on request:
  /// `TEST_RUNNER_DAYTHREAD_LINES_LOOKS=1`; each holds the finger still for seconds). Default size, light.
  @MainActor
  func testLooksAtTheDefaultSizeInLight() async throws {
    try await looks(largest: false, dark: false)
  }

  /// As `testLooksAtTheDefaultSizeInLight`, dark.
  @MainActor
  func testLooksAtTheDefaultSizeInDark() async throws {
    try await looks(largest: false, dark: true)
  }

  /// As `testLooksAtTheDefaultSizeInLight`, at the largest text size.
  @MainActor
  func testLooksAtTheLargestSizeInLight() async throws {
    try await looks(largest: true, dark: false)
  }

  /// As `testLooksAtTheLargestSizeInLight`, dark.
  @MainActor
  func testLooksAtTheLargestSizeInDark() async throws {
    try await looks(largest: true, dark: true)
  }

  /// Each look on a fresh launch over the seed's page, put back after it: `Notes` lifted (its lines dimmed) over the
  /// top of `Slept well`, then the notice of its drop; the drop line at depth 0 (`Notes` over the top of `Long walk`)
  /// and at depth 2 (`Basil` below `Cherry tomatoes`: rows next to each other, which share the screen at the largest
  /// size, as `Kitchen` and `Long walk` did not); the grip on `Long walk`, and that line lifted by its grip; a line typed to the row's
  /// width with the caret at its end and the grip over it. Shots of a hold are taken on a thread of their own (`HoldCamera`).
  @MainActor
  private func looks(largest: Bool, dark: Bool) async throws {
    guard ProcessInfo.processInfo.environment["DAYTHREAD_LINES_LOOKS"] == "1" else {
      throw XCTSkip("on request: TEST_RUNNER_DAYTHREAD_LINES_LOOKS=1")
    }
    let appearance = XCUIDevice.shared.appearance
    addTeardownBlock { XCUIDevice.shared.appearance = appearance }
    XCUIDevice.shared.appearance = dark ? .dark : .light
    let named = "\(largest ? "largest" : "default")-\(dark ? "dark" : "light")"
    let arguments =
      largest ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : []

    var app = try openToday(arguments: arguments)
    try lookWhileHeld("notes-lifted-\(named)", count: 3) {
      self.drag("Notes", to: "Slept well", at: 0.25, holdingFor: 5, in: app)
    }
    XCTAssertTrue(app.showsNotice("Moved 'Notes'", timeout: 10), "the notice")
    keepScreenshot("notice-\(named)")
    try await putTheSeedBack(closing: app, moved: true)

    app = try openToday(arguments: arguments)
    try lookWhileHeld("drop-line-depth-0-\(named)", count: 3) {
      self.drag("Notes", to: "Long walk", at: 0.25, holdingFor: 5, in: app)
    }
    try await putTheSeedBack(closing: app, moved: true)

    app = try openToday(arguments: arguments)
    try lookWhileHeld("drop-line-depth-2-\(named)", count: 3) {
      self.drag("Basil", to: "Cherry tomatoes", at: 0.75, holdingFor: 5, in: app)
    }
    try await putTheSeedBack(closing: app, moved: true)

    app = try openToday(arguments: arguments)
    let walk = app.line("Long walk")
    bringOnScreen(walk, in: app)
    walk.tapAtTheEnd()
    let handle = app.buttons["Drag current section or block"]
    XCTAssertTrue(handle.waitForExistence(timeout: 10), "the grip on the caret's line")
    keepScreenshot("grip-\(named)")
    // Lifted by its grip and held a little above where it was: the grip must be neither in the preview nor on the row.
    try lookWhileHeld("grip-lifted-\(named)", count: 3) {
      let from = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      from.press(
        forDuration: 0.6, thenDragTo: from.withOffset(CGVector(dx: -60, dy: -90)), withVelocity: 400,
        thenHoldForDuration: 5)
    }
    try await putTheSeedBack(closing: app, moved: app.showsNotice("Moved 'Long walk'", timeout: 5))

    app = try openToday(arguments: arguments)
    let typed = try typeToTheRowsWidth(in: app)
    keepScreenshot("full-line-grip-\(named)")
    try await linesServer().waitForLines(of: try Self.linesPage, timeout: 10, "the typed words saved") {
      $0.contains { $0.words == typed }
    }
    try await putTheSeedBack(closing: app, moved: false)
  }

  /// A heading's section held at the bottom edge at the largest size while the list scrolls by itself (on request, as
  /// the other looks): `Good Stuffs` lifted, its two lines dimmed, the rows the scroll brings drawn in full, in light
  /// and dark. Shot from the press on, so the scroll itself is in the pictures, not only where it stopped.
  @MainActor
  func testLooksOfTheAutoscrollAtTheLargestSize() async throws {
    guard ProcessInfo.processInfo.environment["DAYTHREAD_LINES_LOOKS"] == "1" else {
      throw XCTSkip("on request: TEST_RUNNER_DAYTHREAD_LINES_LOOKS=1")
    }
    let appearance = XCUIDevice.shared.appearance
    addTeardownBlock { XCUIDevice.shared.appearance = appearance }
    for dark in [false, true] {
      XCUIDevice.shared.appearance = dark ? .dark : .light
      let app = try openToday(arguments: [
        "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
      ])
      let heading = app.line("Good Stuffs")
      bringOnScreen(heading, in: app)
      try lookWhileHeld("autoscroll-largest-\(dark ? "dark" : "light")", count: 10, hold: 7, lead: 2.5) {
        let list = app.collectionViews.firstMatch
        let bottom = app.tabBars.firstMatch.frame.minY - 24
        let edge = list.coordinate(withNormalizedOffset: .zero)
          .withOffset(CGVector(dx: app.frame.width / 2, dy: bottom - list.frame.minY))
        heading.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
          .press(forDuration: 1.0, thenDragTo: edge, withVelocity: 400, thenHoldForDuration: 7)
      }
      try await putTheSeedBack(closing: app, moved: app.showsNotice("Moved 'Good Stuffs'", timeout: 5))
    }
  }

  /// Runs `press` (which returns when the finger lifts after holding `hold` seconds) while the screen is photographed,
  /// and keeps up to `count` shots of the hold (from `lead` seconds before it: the press and the drag), named `name-1`,
  /// `name-2`, ….
  @MainActor
  private func lookWhileHeld(
    _ name: String, count: Int, hold: TimeInterval = 5, lead: TimeInterval = 0, _ press: () throws -> Void
  ) throws {
    let camera = HoldCamera()
    camera.start()
    try press()
    let shots = camera.finish(holdOf: hold + lead, count: count)
    XCTAssertFalse(shots.isEmpty, "shots of the hold, \(name)")
    for (index, png) in shots.enumerated() {
      let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
      attachment.name = "\(name)-\(index + 1)"
      attachment.lifetime = .keepAlways
      add(attachment)
    }
  }

  /// The caret at the end of `Long walk`, then letters typed after its words until the line would wrap, the last one
  /// taken back: a line that fills its row, with the caret at its end, under the grip (Question 9).
  @MainActor
  private func typeToTheRowsWidth(in app: XCUIApplication) throws -> String {
    let walk = app.line("Long walk")
    bringOnScreen(walk, in: app)
    walk.tapAtTheEnd()
    XCTAssertTrue(eventually(5) { app.focusedLine.value as? String == "Long walk" }, "the caret in Long walk")
    app.useKeyboard(.english)
    let typed = app.focusedLine
    let height = typed.frame.height
    var words = "Long walk"
    for letter in " and then up the hill to the old stone bridge by the river and back home again" {
      typed.typeText(String(letter))
      words.append(letter)
      XCTAssertTrue(typed.waitForValue(words, timeout: 5), "typed \(words)")
      // Read once the value is there: the keystroke's layout is done by then (a predicate wait polls only each second).
      if typed.frame.height > height + 4 {
        typed.typeText(XCUIKeyboardKey.delete.rawValue)
        words.removeLast()
        XCTAssertTrue(typed.waitForValue(words, timeout: 5), "taken back to \(words)")
        XCTAssertTrue(eventually(5) { typed.frame.height <= height + 1 }, "one line again")
        return words
      }
    }
    XCTFail("the line never filled its row: \(words)")
    return words
  }

  /// Ends the app (after its move, if `moved`, reached the server) and puts today's page back as the seed wrote it, for
  /// the next look.
  @MainActor
  private func putTheSeedBack(closing app: XCUIApplication, moved: Bool) async throws {
    let server = try linesServer()
    let page = try Self.linesPage
    let seed = seed
    if moved {
      try await server.requireSoon("the look's change saved") {
        try await !server.document(of: page).utf8.elementsEqual(seed.utf8)
      }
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
