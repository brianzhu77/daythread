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
  private func openToday() throws -> XCUIApplication {
    let app = XCUIApplication.daythread(server: try linesServer().base, store: Wrapper.storeName())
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
