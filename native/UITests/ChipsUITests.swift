import XCTest

/// A date chip's pill by a real touch, on the chips server (`native/scripts/ui-test.sh`, port 3751): a tap on it opens
/// its day, the keyboard put away, though the caret was in another line (Review Focus 1); a long press on it lifts its
/// row, as one on its words does (fix 1: the pill starts no drag of its own).
///
/// Each test reads today's page as the seed wrote it in `setUp` and has it put back when it ends (`ChipsSeed.swift`); a
/// restore that does not land stops the class. Neither test reads the lines' order but its own, and each launches with
/// a store of its own, so the two run in either order.
final class ChipsUITests: XCTestCase, ChipsSeedTests, LinesSeedTests {
  override func setUp() async throws {
    continueAfterFailure = false
    try await stopIfTheChipsSeedChanged()
    restoreTheChipsSeedWhenDone(try await chipsSeedDocument())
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

  /// A long press on `Call Sam`'s pill, the caret in another line (as measured, fix 1), lifts its row: dropped below
  /// `Review the notes` it stands there; moved back the same way, it stands first again.
  @MainActor
  func testPressingAPillMovesItsLine() throws {
    let app = XCUIApplication.daythread(server: try chipsServer().base, store: Wrapper.storeName())
    app.launch()
    XCTAssertTrue(app.buttons[dayHeader(try Wrapper.today())].waitForExistence(timeout: 30), "today's title")
    let call = line(endingWith: " Call Sam", in: app)
    let review = line(endingWith: " Review the notes", in: app)
    bringOnScreen(review, in: app)
    bringOnScreen(call, in: app)
    XCTAssertTrue(callStandsFirst(call, review), "Call Sam stands before Review the notes, as seeded")

    review.tapAtTheEnd()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the caret in Review the notes")
    movePill(of: call, onto: review, at: 0.9, in: app)
    XCTAssertTrue(soon { !self.callStandsFirst(call, review) }, "Call Sam stands after Review the notes")

    review.tapAtTheEnd()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the caret in Review the notes again")
    movePill(of: call, onto: review, at: 0.1, in: app)
    XCTAssertTrue(soon { self.callStandsFirst(call, review) }, "Call Sam stands first again")
  }

  /// Whether `call` stands above `review` on screen.
  @MainActor
  private func callStandsFirst(_ call: XCUIElement, _ review: XCUIElement) -> Bool {
    call.exists && review.exists && call.frame.midY < review.frame.midY
  }

  /// Presses `held`'s pill for a second and drags it to `fraction` of `landing`'s height, holding there half a second.
  @MainActor
  private func movePill(of held: XCUIElement, onto landing: XCUIElement, at fraction: CGFloat, in app: XCUIApplication) {
    bringOnScreen(landing, in: app)
    bringOnScreen(held, in: app)
    XCTAssertTrue(framed(landing, in: app), "\(landing) is on screen with \(held)")
    pillPoint(of: held).press(
      forDuration: 1.0, thenDragTo: landing.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: fraction)),
      withVelocity: 400, thenHoldForDuration: 0.5)
  }

  /// Waits up to five seconds for `holds`.
  @MainActor
  private func soon(_ holds: @escaping () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(5)
    repeat {
      if holds() { return true }
      RunLoop.current.run(until: Date().addingTimeInterval(0.2))
    } while Date() < deadline
    return holds()
  }
}
