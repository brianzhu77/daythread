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
