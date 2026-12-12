import Synchronization
import XCTest

/// What the classes that run on the lines server (`native/scripts/ui-test.sh`, port 3750) share: one seed, so one mark of
/// its change.
enum LinesSeed {
  /// The first test whose restore could not put today's page back, and why: every later test of the class stops in
  /// `setUp`, naming it. Set once. Also written to the seeded server (`SeededServer.markSeedChanged`): the test runner
  /// is restarted after a failure in an async test, which forgets this.
  static let changedBy = Mutex<String?>(nil)

  /// The page the tests move lines on, and its mark of a change.
  static let markPage = "lines-seed-changed"

  /// How many drags of the list `bringOnScreen` makes at most, both ways together: the 17 rows of the seed at the largest
  /// text size are a dozen screens, so down to the end and up to the top again fits with room.
  static let dragsToSearch = 80
}

/// A test class on the lines server: today's page as the seed wrote it (read once, in `setUp`, and put back when the
/// test ends), and the helpers to bring a line on screen and drag one onto another.
protocol LinesSeedTests: XCTestCase {}

extension LinesSeedTests {
  func linesServer() throws -> SeededServer {
    SeededServer(base: try Wrapper.value("DAYTHREAD_LINES_SERVER_URL"))
  }

  /// Today's page's id on the lines server.
  static var linesPage: String {
    get throws { "day:\(Words.iso(try Wrapper.today()))" }
  }

  /// Today's page's stored document as the server holds it now: in `setUp`, the seed's, to be put back by
  /// `restoreTheSeedWhenDone`.
  func seedDocument() async throws -> String {
    try await linesServer().document(of: try Self.linesPage)
  }

  /// Stops the test in `setUp` when an earlier restore did not land (here or on the server).
  func stopIfTheSeedChanged() async throws {
    if let first = LinesSeed.changedBy.withLock({ $0 }) { throw SeedChanged(first: first) }
    if let first = try await linesServer().seedChangedMark(page: LinesSeed.markPage) {
      throw SeedChanged(first: first)
    }
  }

  // MARK: Putting the seed back

  /// Ends the app and then, when the server's page is not `seed` byte for byte, saves `seed` back and waits until the
  /// server holds it. A restore that does not land marks the seed changed (here and on the server) and fails, so every
  /// later test of the class stops in `setUp`.
  ///
  /// The app is ended in a synchronous teardown block of its own, added after the restore's, so it runs first: an async
  /// teardown block on the main actor never runs after a failure that stopped the test, and the run then hangs in
  /// `Tear Down` (`DraftUITests`); and the app must not save over the restore.
  func restoreTheSeedWhenDone(_ seed: String) {
    let testName = name
    let server = try? linesServer()
    let page = try? Self.linesPage
    addTeardownBlock {
      do {
        guard let server, let page else { throw RestoreFailed("the lines server or its day is not known") }
        if try await !Self.holds(seed, on: page, server: server) {
          try await server.requireSave(pageId: page, document: seed)
        }
        try await server.requireSoon("today's page as the seed wrote it") {
          try await Self.holds(seed, on: page, server: server)
        }
      } catch {
        let said = "\(testName) could not put today's lines back (\(error))"
        LinesSeed.changedBy.withLock { if $0 == nil { $0 = said } }
        // Once more if the first try fails: a server blip would let the class run on a changed seed after a restart.
        var marked = (try? await server?.markSeedChanged(said, page: LinesSeed.markPage)) != nil
        if !marked { marked = (try? await server?.markSeedChanged(said, page: LinesSeed.markPage)) != nil }
        XCTFail("\(said); the seed is changed for the rest of this run\(marked ? "" : " (the server was not told)")")
      }
    }
    addTeardownBlock { XCUIApplication().terminate() }
  }

  /// Whether the server's page holds `document`, compared by UTF-8 bytes (a `String` `==` is canonical equivalence).
  private static func holds(_ document: String, on page: String, server: SeededServer) async throws -> Bool {
    try await server.document(of: page).utf8.elementsEqual(document.utf8)
  }

  // MARK: Reaching and dragging lines

  /// Drags the page until `element`'s top is within 40 points under the navigation bar, or the page goes no further.
  @MainActor
  func bringNearTheTop(_ element: XCUIElement, in app: XCUIApplication) {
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

  /// Brings the element on screen by its FRAME (a line's text view lies under a control that covers it, so `isHittable`
  /// is no test and `reach` cannot be used), and fails with what it saw when it cannot. See `tryToBringOnScreen`.
  @MainActor
  func bringOnScreen(
    _ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
  ) {
    XCTAssertTrue(
      tryToBringOnScreen(element, in: app), "\(element) is not on screen: \(whereIs(element))", file: file,
      line: line)
  }

  /// Drags the list a little at a time until the element's frame lies between the navigation bar and the tab bar; false
  /// when it never does. The list holds only the rows it shows, so an element that is not in the tree is looked for both
  /// ways: down first, and when the page's end is met (the page does not move any more) up, to its top; it is not there
  /// when both ends were met. An element in the tree but off screen is moved toward by where its frame is.
  @MainActor
  func tryToBringOnScreen(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
    let list = app.collectionViews.firstMatch
    guard list.waitForExistence(timeout: 10) else { return false }
    var searchingDown = true
    var endsMet = 0
    var seen = shownLines(in: app)
    for _ in 0..<LinesSeed.dragsToSearch {
      if framed(element, in: app) { return true }
      if element.exists, waitForFrame(element, in: app) { return true }
      let revealAbove =
        element.exists ? element.frame.minY < app.navigationBars.firstMatch.frame.maxY : !searchingDown
      // Within what the list shows above the keyboard, if one is up: a drag that starts or ends on it is the
      // keyboard's (a key typed, or the keyboard dragged down).
      let shown = shownSpan(in: app)
      let start = list.coordinate(withNormalizedOffset: .zero)
        .withOffset(CGVector(dx: list.frame.width / 2, dy: (shown.top + shown.bottom) / 2 - list.frame.minY))
      let reach = min(300, (shown.bottom - shown.top) * 0.4)
      start.press(
        forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: revealAbove ? reach : -reach)),
        withVelocity: .slow, thenHoldForDuration: 0.1)
      guard !element.exists else { continue }
      let now = shownLines(in: app)
      if now == seen {
        endsMet += 1
        if endsMet == 2 { return false }
        searchingDown.toggle()
      }
      seen = now
    }
    return framed(element, in: app)
  }

  /// A person's drag of one line onto another: both rows on screen at once by their frames, then a press of one second in
  /// the middle of the line `words` (the list's long press that lifts it), dragged at 400 points a second to the line
  /// `target` at its middle horizontally and `fraction` of its height down (0 its top edge, 1 its bottom), and held for
  /// half a second there before the finger lifts. Bringing the second row on screen can push the first off (the list
  /// holds only the rows it shows): the farther one is brought second the other way round too, and when the two cannot
  /// share the screen the drag is not made and the test fails saying so.
  @MainActor
  func drag(
    _ words: String, to target: String, at fraction: CGFloat, holdingFor hold: TimeInterval = 0.5,
    in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
  ) {
    let held = app.line(words), landing = app.line(target)
    var shared = false
    for order in [[held, landing], [landing, held]] {
      for element in order {
        guard tryToBringOnScreen(element, in: app) else {
          XCTFail("\(element) is not on screen: \(whereIs(element))", file: file, line: line)
          return
        }
      }
      if framed(held, in: app) && framed(landing, in: app) {
        shared = true
        break
      }
    }
    guard shared else {
      XCTFail(
        "the lines \"\(words)\" and \"\(target)\" cannot be on screen together: \(whereIs(held)); \(whereIs(landing))",
        file: file, line: line)
      return
    }
    let from = held.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    let to = landing.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: fraction))
    from.press(forDuration: 1.0, thenDragTo: to, withVelocity: 400, thenHoldForDuration: hold)
  }

  /// Whether the element's frame is wholly under the navigation bar and above the tab bar, and above the keyboard while
  /// one is up (a press on a row under it is a key's).
  @MainActor
  func framed(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
    guard element.exists else { return false }
    let shown = shownSpan(in: app)
    return element.frame.minY >= shown.top - 1 && element.frame.maxY <= shown.bottom + 1
  }

  /// The part of the screen the list shows rows in: under the navigation bar, above the tab bar and the keyboard.
  @MainActor
  private func shownSpan(in app: XCUIApplication) -> (top: CGFloat, bottom: CGFloat) {
    let top = app.navigationBars.firstMatch.frame.maxY
    let tabs = app.tabBars.firstMatch
    var bottom = tabs.exists ? tabs.frame.minY : app.windows.firstMatch.frame.maxY
    let keyboard = app.keyboards.firstMatch
    if keyboard.exists { bottom = min(bottom, keyboard.frame.minY) }
    return (top, bottom)
  }

  /// Where the element is, for a failure's message.
  @MainActor
  private func whereIs(_ element: XCUIElement) -> String {
    element.exists ? "frame \(element.frame)" : "not in the list"
  }

  /// The lines the list shows now, each with where it stands: two readings are equal only when the page did not move.
  @MainActor
  private func shownLines(in app: XCUIApplication) -> [String] {
    app.lines.map { "\($0.value as? String ?? "") \(Int($0.frame.minY))" }
  }

  /// A short wait for the frame, for an element in the tree that the list is still scrolling to.
  @MainActor
  private func waitForFrame(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
    let check = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in self.framed(element, in: app) }, object: nil)
    return XCTWaiter.wait(for: [check], timeout: 2) == .completed
  }
}
