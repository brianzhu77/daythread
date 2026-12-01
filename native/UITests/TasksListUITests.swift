import XCTest

/// The Tasks list as a person meets it, on `TasksListTestHost` (a list of four to-dos, no server) until the Tasks
/// screen exists: a swipe left open on one row is closed when another row's circle or `⋯` acts, and VoiceOver is
/// handed each row as three elements with the menu's items in its order.
final class TasksListUITests: XCTestCase {
  override func setUp() {
    continueAfterFailure = false
  }

  /// The host, on a store of its own and a server that is never there: it asks nothing of either.
  private func launch() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = [
      "-DaythreadTasksListTestHost", "YES", "-DaythreadServerURL", "http://127.0.0.1:9",
      "-DaythreadStoreName", "test-tasks-list-host", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    return app
  }

  /// The swipe's own `More`, inside the list (the navigation bar's overflow button has the same name).
  private func swipeMore(_ app: XCUIApplication) -> XCUIElement {
    app.collectionViews.firstMatch.buttons["More"]
  }

  private func report(_ app: XCUIApplication) -> XCUIElement {
    app.staticTexts["TasksListTestHost.report"]
  }

  /// Waits for the host's report to read `words`.
  private func waitForReport(_ words: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line)
  {
    let said = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", words), object: report(app))
    XCTAssertEqual(
      XCTWaiter().wait(for: [said], timeout: 5), .completed, "the report reads '\(report(app).label)'", file: file,
      line: line)
  }

  /// `Call the bank`'s trailing swipe opened as a person does it: a drag leftwards, let go while moving (UI
  /// automation's own `swipeLeft()` opens no list's swipe).
  private func openTheBanksSwipe(_ app: XCUIApplication) {
    let words = app.descendants(matching: .any)["Call the bank, Due today"]
    XCTAssertTrue(words.waitForExistence(timeout: 10))
    let start = words.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
    start.press(
      forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -220, dy: 0)), withVelocity: .slow,
      thenHoldForDuration: 0)
    XCTAssertTrue(swipeMore(app).waitForExistence(timeout: 5), "the swipe opens")
  }

  func test_a_tap_on_another_rows_circle_closes_the_open_swipe_and_ticks() {
    let app = launch()
    openTheBanksSwipe(app)
    app.buttons["Mark Pack the bag done"].tap()
    waitForReport("ticked pack", in: app)
    XCTAssertTrue(swipeMore(app).waitForNonExistence(timeout: 5), "the swipe is closed")
  }

  func test_an_item_of_another_rows_menu_closes_the_open_swipe_and_is_chosen() {
    let app = launch()
    openTheBanksSwipe(app)
    app.buttons["Actions for Pack the bag"].tap()
    let tomorrow = app.buttons["Tomorrow · Fri 11/27"]
    XCTAssertTrue(tomorrow.waitForExistence(timeout: 5), "⋯ opens its menu")
    tomorrow.tap()
    waitForReport("chose Tomorrow · Fri 11/27 on pack", in: app)
    XCTAssertTrue(swipeMore(app).waitForNonExistence(timeout: 5), "the swipe is closed")
  }

  /// The swipe's own action runs `perform`, which ends any open swipe inside UIKit's action handler.
  func test_the_swipes_own_action_runs_and_leaves_no_swipe_open() {
    let app = launch()
    openTheBanksSwipe(app)
    // The control's `Not today` segment has the same name: the swipe's is the one level with its `More`.
    let more = swipeMore(app).frame
    let notToday = app.collectionViews.firstMatch.buttons.matching(identifier: "Not today").allElementsBoundByIndex
      .first { abs($0.frame.midY - more.midY) < 1 }
    XCTAssertNotNil(notToday, "the swipe's first action")
    guard let notToday else { return }
    notToday.tap()
    waitForReport("chose Not today on bank", in: app)
    XCTAssertTrue(swipeMore(app).waitForNonExistence(timeout: 5), "the swipe is closed")
    XCTAssertEqual(app.state, .runningForeground, "the app is alive")
    XCTAssertTrue(app.buttons["Mark Pack the bag done"].isHittable, "the list still answers")
  }

  func test_voiceover_is_handed_three_elements_and_the_menus_items_in_order() {
    let app = launch()
    XCTAssertTrue(app.buttons["Mark Pack the bag done"].waitForExistence(timeout: 10))
    app.toolbars.buttons["Read"].tap()
    waitForReport(
      "a11y 3 | Mark Pack the bag done=not done{} | Pack the bag={Not today;Tomorrow · Fri 11/27;"
        + "This weekend · Sat 11/28;Next week · Mon 11/30;Pick date…} | Actions for Pack the bag={}", in: app)
  }
}
