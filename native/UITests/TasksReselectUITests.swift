import Foundation
import XCTest

/// The Tasks tab tapped again (§15.7, D2), on the real screen: from a scrolled list with its large title collapsed,
/// the list goes to its very top with the title expanded, still on its list; only a tap at that top shows `Today`.
/// Read only: the seeded morning server (3743) is not changed. At the largest text size, so `Open` scrolls.
final class TasksReselectUITests: XCTestCase {
  /// Waits up to `timeout` seconds for the navigation bar's height to satisfy `holds`.
  @MainActor
  private func waitForBar(
    _ app: XCUIApplication, _ holds: @escaping (CGFloat) -> Bool, timeout: TimeInterval = 10
  ) -> Bool {
    let bar = app.navigationBars.firstMatch
    let check = NSPredicate { _, _ in bar.exists && holds(bar.frame.height) }
    return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: check, object: nil)], timeout: timeout)
      == .completed
  }

  @MainActor
  func test_tapped_again_the_list_goes_to_its_top_with_the_title_expanded_then_to_today() throws {
    let server = try Wrapper.value("DAYTHREAD_MORNING_SERVER_URL")
    let app = XCUIApplication.daythread(server: server, store: Wrapper.storeName())
    app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    app.launch()
    let tasksTab = app.tabBars.buttons["Tasks"]
    XCTAssertTrue(tasksTab.waitForExistence(timeout: 30))
    tasksTab.tap()
    let control = app.collectionViews.buttons["Today"]
    XCTAssertTrue(control.waitForExistence(timeout: 30))
    XCTAssertTrue(waitForBar(app) { $0 > 90 }, "the large title shows at first")
    let expanded = app.navigationBars.firstMatch.frame.height

    control.tap()
    let open = app.buttons["Open"].firstMatch
    XCTAssertTrue(open.waitForExistence(timeout: 5))
    open.tap()
    XCTAssertTrue(app.collectionViews.buttons["Open"].waitForExistence(timeout: 5))
    let list = app.collectionViews.firstMatch
    list.swipeUp()
    list.swipeUp()
    XCTAssertTrue(waitForBar(app) { $0 < expanded - 20 }, "scrolled, the title collapses into the bar")

    tasksTab.tap()
    XCTAssertTrue(waitForBar(app) { abs($0 - expanded) < 1 }, "at the very top, the title expanded again")
    XCTAssertTrue(app.collectionViews.buttons["Open"].exists, "still the list he chose")

    tasksTab.tap()
    XCTAssertTrue(app.collectionViews.buttons["Today"].waitForExistence(timeout: 10), "at the top, Today")
    app.terminate()
  }
}
