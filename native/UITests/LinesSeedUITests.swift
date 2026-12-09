import XCTest

/// The lines seed (`native/scripts/ui-test.sh`, port 3750) read on the real screen, and the helpers of `LinesSeed.swift`
/// run once: the page as the seed wrote it, top to bottom, with its two events rows, at the default and the largest text
/// size. It writes nothing, so it restores nothing.
final class LinesSeedUITests: XCTestCase, LinesSeedTests {
  override func setUp() async throws {
    continueAfterFailure = false
    try await stopIfTheSeedChanged()
  }

  /// The first row is the template's `TODO`; the last line of the page is brought on screen (the page is longer than the
  /// screen at the largest size: a search down), then the first again (a search up: the list holds only the rows it
  /// shows); the two events rows are there with their time, title and place, whatever the hour.
  @MainActor
  func test_the_seeded_page_reads_top_to_bottom() throws {
    try readThePage(arguments: [], named: "default text")
    try readThePage(
      arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"],
      named: "largest text")
  }

  @MainActor
  private func readThePage(arguments: [String], named size: String) throws {
    let app = XCUIApplication.daythread(server: try linesServer().base, store: Wrapper.storeName())
    app.launchArguments += arguments
    addTeardownBlock { app.terminate() }
    app.launch()
    XCTAssertTrue(app.buttons[dayHeader(try Wrapper.today())].waitForExistence(timeout: 30), "today's title, \(size)")

    let first = app.line("TODO")
    XCTAssertTrue(first.waitForExistence(timeout: 30), "the first row reads TODO, \(size)")
    keepScreenshot("the top of the page, \(size)")

    let last = app.textViews.matching(NSPredicate(format: "value BEGINSWITH %@", "Dentist")).firstMatch
    bringOnScreen(last, in: app)
    XCTAssertTrue(framed(last, in: app), "the last row is on screen, \(size)")
    keepScreenshot("the bottom of the page, \(size)")

    bringOnScreen(first, in: app)
    XCTAssertTrue(framed(first, in: app), "the first row is on screen again, \(size)")

    // The events rows, under the `Events` heading: a chip's row reads its time, the line's words and where it is.
    for label in ["9:30 AM, Standup, in Notes", "3:00 PM, Dentist, in Notes"] {
      let row = app.cells.matching(NSPredicate(format: "label == %@", label)).firstMatch
      bringOnScreen(row, in: app)
      XCTAssertTrue(framed(row, in: app), "the events row \"\(label)\" is on screen, \(size)")
    }
    keepScreenshot("the events rows, \(size)")
    app.terminate()
  }

  @MainActor
  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
