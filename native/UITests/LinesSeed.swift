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

  /// Drags the list a little at a time until the element's FRAME lies between the navigation bar and the tab bar: a
  /// line's text view lies under a control that covers it, so `isHittable` is no test and `reach` cannot be used. The
  /// list keeps no row it has not scrolled to, so an element that is not there yet is looked for further down first.
  @MainActor
  func bringOnScreen(
    _ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
  ) {
    let list = app.collectionViews.firstMatch
    XCTAssertTrue(list.waitForExistence(timeout: 10), "the list", file: file, line: line)
    for _ in 0..<12 {
      if framed(element, in: app) || waitForFrame(element, in: app) { return }
      let down = element.exists && element.frame.minY < app.navigationBars.firstMatch.frame.maxY
      let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
      start.press(
        forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: down ? 220 : -220)), withVelocity: .slow,
        thenHoldForDuration: 0.1)
    }
    XCTAssertTrue(
      framed(element, in: app), "\(element) on screen: \(element.exists ? "\(element.frame)" : "none")",
      file: file, line: line)
  }

  /// Whether the element's frame is wholly under the navigation bar and above the tab bar.
  @MainActor
  private func framed(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
    guard element.exists else { return false }
    let top = app.navigationBars.firstMatch.frame.maxY
    let tabs = app.tabBars.firstMatch
    let bottom = tabs.exists ? tabs.frame.minY : app.windows.firstMatch.frame.maxY
    return element.frame.minY >= top - 1 && element.frame.maxY <= bottom + 1
  }

  /// A short wait for the frame: a predicate's wait of a second can end before it is evaluated again, so it is read at
  /// once first, by the caller.
  @MainActor
  private func waitForFrame(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
    let check = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in self.framed(element, in: app) }, object: nil)
    return XCTWaiter.wait(for: [check], timeout: 2) == .completed
  }

  /// A person's drag of one line onto another: both rows brought on screen by their frames, then a press of one second
  /// in the middle of the line `words` (the list's long press that lifts it), dragged at 400 points a second to the line
  /// `target` at its middle horizontally and `fraction` of its height down (0 its top edge, 1 its bottom), and held for
  /// half a second there before the finger lifts.
  @MainActor
  func drag(
    _ words: String, to target: String, at fraction: CGFloat, in app: XCUIApplication,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let held = app.line(words), landing = app.line(target)
    bringOnScreen(held, in: app, file: file, line: line)
    bringOnScreen(landing, in: app, file: file, line: line)
    let from = held.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    let to = landing.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: fraction))
    from.press(forDuration: 1.0, thenDragTo: to, withVelocity: 400, thenHoldForDuration: 0.5)
  }
}
