import XCTest

/// A date chip's pill by a real touch, on the chips server (`native/scripts/ui-test.sh`, port 3751): a tap on it opens
/// its day, the keyboard put away, though the caret was in another line (Review Focus 1). It writes nothing: a tap opens
/// a day, and each test launches with a store of its own.
final class ChipsUITests: XCTestCase, ChipsSeedTests, LinesSeedTests {
  override func setUp() async throws {
    continueAfterFailure = false
  }

  /// The line whose words (as VoiceOver reads them: a chip as its label) end with `ending`.
  private func line(endingWith ending: String, in app: XCUIApplication) -> XCUIElement {
    app.textViews.matching(NSPredicate(format: "value ENDSWITH %@", ending)).firstMatch
  }

  @MainActor
  func testTappingAChipOpensItsDay() throws {
    let today = try Wrapper.today()
    let app = XCUIApplication.daythread(server: try chipsServer().base, store: Wrapper.storeName())
    addTeardownBlock { app.terminate() }
    app.launch()
    let todaysTitle = app.buttons[dayHeader(today)]
    let tomorrowsTitle = app.buttons[dayHeader(today, adding: 1)]
    XCTAssertTrue(todaysTitle.waitForExistence(timeout: 30), "today's title")
    XCTAssertFalse(tomorrowsTitle.exists, "tomorrow is not shown before the tap")

    // The caret in another line, the keyboard up.
    let review = line(endingWith: " Review the notes", in: app)
    bringOnScreen(review, in: app)
    review.tapAtTheEnd()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard is up")

    // `Call Sam`'s line starts with its pill (`Tomorrow · 3 PM`).
    let call = line(endingWith: " Call Sam", in: app)
    bringOnScreen(call, in: app)
    pillPoint(of: call).tap()

    XCTAssertTrue(tomorrowsTitle.waitForExistence(timeout: 10), "tomorrow's title")
    XCTAssertFalse(todaysTitle.exists, "today's title is gone")
    // The keyboard slides down: waited for, bounded.
    let down = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.keyboards.firstMatch)
    _ = XCTWaiter.wait(for: [down], timeout: 5)
    XCTAssertEqual(app.keyboards.count, 0, "the keyboard is put away")
  }
}
