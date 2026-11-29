import XCTest

/// The day draft (`native-phase-1.md` §13, slice 1d.2a): the draft's line under the title and each open suggestion as a
/// row of today's page, with its `checkmark` and `xmark`, on the draft's own seeded server (`native/scripts/ui-test.sh`,
/// port 3744; 3745 is the same server with each command held 3 seconds). Today's draft is written by hand there:
/// `Water the ferns` (no anchor, skipped four and three days ago), the template's empty to-do, then `Book the flights`
/// (filling it, drawn after it), `Call the dentist`, `Renew the passport` (a new to-do) and `Pack the charger` (a
/// bullet). Each test that acts ends with its `Undo`, or has the server put the draft back when it ends, so every test
/// meets the seed as it was: `5 suggestions`. Today is the server's, read from the wrapper.
final class DraftUITests: XCTestCase {
  /// Nothing listens on the discard port, so the app is offline.
  private static let noServer = "http://127.0.0.1:9"
  /// What an empty row's cell reads as: the zero-width space the list gives a line with no words.
  private static let emptyRow = "\u{200B}"

  override func setUp() {
    continueAfterFailure = false
  }

  override func tearDown() {
    XCUIDevice.shared.orientation = .portrait
  }

  // MARK: What shows

  @MainActor
  func test_the_line_and_the_suggestions_show() throws {
    let today = try Wrapper.today()
    let app = try open()

    XCTAssertTrue(app.staticTexts["5 suggestions"].exists, "the line's words")
    XCTAssertTrue(app.buttons["Apply all"].exists)
    XCTAssertTrue(app.buttons["Dismiss"].exists)
    XCTAssertFalse(app.staticTexts["Couldn’t draft"].exists)

    // The web's places: one with no anchor right after the planning heading (an empty row is no to-do of the run under
    // it); one that fills the empty to-do, and those after it, after that row, in the draft's order.
    let made = Words.shortLabel(today, adding: -8)
    XCTAssertEqual(
      try cellLabels(in: app, from: "TODO", to: "Events"),
      [
        "TODO",
        "Suggestion, Water the ferns, \(Self.skippedFull(today))",
        Self.emptyRow,
        "Suggestion, Book the flights, \(made)",
        "Suggestion, Call the dentist, \(made)",
        "Suggestion, Renew the passport",
        "Suggestion, Pack the charger",
        "Events",
      ])
    // Shown under the words: the age, or the skipped days in their short form.
    XCTAssertTrue(suggestion("Book the flights, \(made)", in: app).staticTexts[made].exists, "the age")
    let skippedShort = "skipped \(Words.weekday(today, adding: -4)), \(Words.weekday(today, adding: -3))"
    XCTAssertTrue(
      suggestion("Water the ferns, \(Self.skippedFull(today))", in: app).staticTexts[skippedShort].exists,
      "the skipped days, short")
    keepScreenshot("the line and the suggestions", of: app)
    app.terminate()
  }

  /// VoiceOver's order is the list's: each suggestion is a cell of its own, right after the cell of the last line of
  /// its anchor's block, never an element inside a line's cell. UI automation builds a cell's elements from its views,
  /// so it also lists the suggestion's buttons, words and marks under it; VoiceOver hears the cell as one element with
  /// the custom actions `Apply` and `Skip`, which UI automation cannot read (`DraftSuggestionTests` holds them).
  @MainActor
  func test_voiceover_order_puts_each_suggestion_after_its_line() throws {
    let today = try Wrapper.today()
    let app = try open()
    let labels = try cellLabels(in: app, from: "TODO", to: "Events")
    let made = Words.shortLabel(today, adding: -8)
    func after(_ label: String) -> String? {
      labels.firstIndex(of: label).flatMap { $0 > 0 ? labels[$0 - 1] : nil }
    }
    XCTAssertEqual(after("Suggestion, Water the ferns, \(Self.skippedFull(today))"), "TODO", "after the heading")
    XCTAssertEqual(after("Suggestion, Book the flights, \(made)"), Self.emptyRow, "after the empty to-do it fills")
    XCTAssertEqual(after("Suggestion, Call the dentist, \(made)"), "Suggestion, Book the flights, \(made)")
    XCTAssertEqual(after("Suggestion, Renew the passport"), "Suggestion, Call the dentist, \(made)")
    XCTAssertEqual(after("Suggestion, Pack the charger"), "Suggestion, Renew the passport")

    let suggestions = NSPredicate(format: "label BEGINSWITH %@", "Suggestion, ")
    let lineCells = app.cells.matching(NSCompoundPredicate(notPredicateWithSubpredicate: suggestions))
    XCTAssertEqual(
      lineCells.containing(suggestions).count, 0, "no suggestion is an element inside a line's cell")
    for words in ["Book the flights", "Call the dentist", "Renew the passport", "Pack the charger"] {
      let cell = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Suggestion, \(words)")).firstMatch
      XCTAssertTrue(cell.buttons["Apply \(words)"].exists, "\(words): its checkmark, named")
      XCTAssertTrue(cell.buttons["Skip \(words)"].exists, "\(words): its xmark, named")
      XCTAssertEqual(cell.textViews.count, 0, "\(words): no text view, so the caret never enters it")
    }
    app.terminate()
  }

  // MARK: Apply

  /// The suggestion leaves and its row is a line of the page, with 1c's marks; the server holds the item applied.
  @MainActor
  func test_apply() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let app = try open()

    app.buttons["Apply Call the dentist"].tap()
    XCTAssertTrue(app.showsNotice("Applied", timeout: 30), "the notice")
    XCTAssertTrue(app.buttons["Undo"].exists, "with Undo")
    // Taken while the notice shows; everything else is read after.
    keepScreenshot("applied, with undo", of: app)

    XCTAssertFalse(suggestion("Call the dentist, \(Words.shortLabel(today, adding: -8))", in: app).exists)
    XCTAssertEqual(try marks(of: "Call the dentist", in: app), "Since \(Words.monthDay(today, adding: -8))")
    XCTAssertTrue(app.staticTexts["4 suggestions"].waitForExistence(timeout: 5), "the line counts what is shown")
    try await server.waitForDraftItems(["i2"], "applied", on: Self.todayPage(today))
    app.terminate()
  }

  @MainActor
  func test_apply_then_undo() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let app = try open()

    app.buttons["Apply Call the dentist"].tap()
    // The notice lives 8 seconds (`Skipped` 10): Undo is tapped as soon as it is there, the rest read afterwards.
    XCTAssertTrue(app.showsNotice("Applied", timeout: 30), "the notice")
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.exists, "the notice offers Undo")
    undo.tap()

    XCTAssertTrue(app.showsNotice("Undone", timeout: 30), "the notice")
    XCTAssertTrue(
      suggestion("Call the dentist, \(Words.shortLabel(today, adding: -8))", in: app).waitForExistence(timeout: 30),
      "the suggestion back")
    XCTAssertTrue(app.staticTexts["5 suggestions"].waitForExistence(timeout: 30))
    XCTAssertFalse(app.line("Call the dentist").exists, "its row gone")
    try await server.waitForDraftItems(["i2"], "open", on: Self.todayPage(today))
    app.terminate()
  }

  @MainActor
  func test_apply_all() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let app = try open()

    app.buttons["Apply all"].tap()
    XCTAssertTrue(app.showsNotice("Applied 5", timeout: 30), "the server's count")
    XCTAssertTrue(app.buttons["Undo"].exists, "with Undo")

    for words in ["Book the flights", "Call the dentist", "Water the ferns", "Renew the passport", "Pack the charger"] {
      XCTAssertTrue(app.line(words).waitForExistence(timeout: 10), "the row \(words) on the page")
    }
    let anySuggestion = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Suggestion, ")).firstMatch
    XCTAssertFalse(anySuggestion.exists, "no suggestion left")
    XCTAssertFalse(app.buttons["Apply all"].exists, "a ready draft with nothing open has no line")
    keepScreenshot("after apply all", of: app)
    try await server.waitForDraftItems(["i1", "i2", "i3", "i4", "i5"], "applied", on: Self.todayPage(today))
    app.terminate()
  }

  @MainActor
  func test_apply_all_then_undo() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let app = try open()

    app.buttons["Apply all"].tap()
    // The notice lives 8 seconds (`Skipped` 10): Undo is tapped as soon as it is there, the rest read afterwards.
    XCTAssertTrue(app.showsNotice("Applied 5", timeout: 30), "the notice")
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.exists, "the notice offers Undo")
    undo.tap()

    XCTAssertTrue(app.showsNotice("Undone", timeout: 30), "the notice")
    XCTAssertTrue(app.staticTexts["5 suggestions"].waitForExistence(timeout: 30), "all five back")
    XCTAssertEqual(app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Suggestion, ")).count, 5)
    try await server.waitForDraftItems(["i1", "i2", "i3", "i4", "i5"], "open", on: Self.todayPage(today))
    app.terminate()
  }

  // MARK: Skip

  /// `Skipped` stays 10 seconds (the web's time for it; the others keep theirs).
  @MainActor
  func test_skip() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let app = try open()

    app.buttons["Skip Pack the charger"].tap()
    XCTAssertTrue(app.showsNotice("Skipped", timeout: 30), "the notice")
    let shown = Date()
    XCTAssertTrue(app.buttons["Undo"].exists, "with Undo")
    keepScreenshot("skipped, with undo", of: app)

    XCTAssertFalse(suggestion("Pack the charger", in: app).exists, "the suggestion leaves")
    XCTAssertFalse(app.line("Pack the charger").exists, "no row is made")
    XCTAssertTrue(app.staticTexts["4 suggestions"].waitForExistence(timeout: 5))
    // Past the 6 seconds a failure's notice lives (`shown` is read late, so the margin to its own 10 is kept wide), and
    // gone soon after its 10.
    try await Task.sleep(nanoseconds: UInt64(max(0, shown.addingTimeInterval(7).timeIntervalSinceNow) * 1e9))
    XCTAssertTrue(app.noticeIsShown("Skipped"), "still there after 7 seconds")
    let gone = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in !app.noticeIsShown("Skipped") }, object: nil)
    XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 6), .completed, "gone by 13 seconds")
    try await server.waitForDraftItems(["i5"], "skipped", on: Self.todayPage(today))
    app.terminate()
  }

  @MainActor
  func test_skip_then_undo() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let app = try open()

    app.buttons["Skip Pack the charger"].tap()
    // The notice lives 8 seconds (`Skipped` 10): Undo is tapped as soon as it is there, the rest read afterwards.
    XCTAssertTrue(app.showsNotice("Skipped", timeout: 30), "the notice")
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.exists, "the notice offers Undo")
    undo.tap()

    XCTAssertTrue(app.showsNotice("Undone", timeout: 30), "the notice")
    XCTAssertTrue(suggestion("Pack the charger", in: app).waitForExistence(timeout: 30), "the suggestion back")
    XCTAssertTrue(app.staticTexts["5 suggestions"].exists)
    try await server.waitForDraftItems(["i5"], "open", on: Self.todayPage(today))
    app.terminate()
  }

  @MainActor
  func test_dismiss_then_undo() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let app = try open()

    app.buttons["Dismiss"].tap()
    // The notice lives 8 seconds (`Skipped` 10): Undo is tapped as soon as it is there, the rest read afterwards.
    XCTAssertTrue(app.showsNotice("Skipped 5", timeout: 30), "the server's count")
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.exists, "the notice offers Undo")
    XCTAssertFalse(app.buttons["Dismiss"].exists, "the line goes with the suggestions")
    undo.tap()

    XCTAssertTrue(app.showsNotice("Undone", timeout: 30), "the notice")
    XCTAssertTrue(app.staticTexts["5 suggestions"].waitForExistence(timeout: 30), "all five back")
    XCTAssertEqual(app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Suggestion, ")).count, 5)
    try await server.waitForDraftItems(["i1", "i2", "i3", "i4", "i5"], "open", on: Self.todayPage(today))
    app.terminate()
  }

  // MARK: When it is not done

  /// A suggestion decided through the server after the app drew it: the app sends it, the server answers `Nothing to
  /// apply`, and the notice says so.
  @MainActor
  func test_a_suggestion_skipped_elsewhere_is_not_applied() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let app = try open()

    // Another device skips it; the app has not loaded since (it asks for no state between actions).
    try await server.send(["type": "skip-draft", "pageId": Self.todayPage(today), "itemIds": ["i2"]])
    app.buttons["Apply Call the dentist"].tap()
    XCTAssertTrue(app.showsNotice("Not applied · changed elsewhere", timeout: 30), "the notice")
    XCTAssertFalse(app.buttons["Undo"].exists, "nothing to undo")
    keepScreenshot("not applied, changed elsewhere", of: app)
    XCTAssertFalse(app.line("Call the dentist").exists, "no row is made")
    try await server.waitForDraftItems(["i2"], "skipped", on: Self.todayPage(today))
    app.terminate()
  }

  /// A draft's action needs a connection: offline it is not sent, nothing changes, and the notice says so.
  @MainActor
  func test_apply_with_no_server_is_not_done() throws {
    let store = Wrapper.storeName()
    try open(store: store).terminate()

    let app = XCUIApplication.daythread(server: Self.noServer, store: store)
    app.launch()
    XCTAssertTrue(app.staticTexts["Offline · showing what was last loaded"].waitForExistence(timeout: 30))
    XCTAssertTrue(app.staticTexts["5 suggestions"].waitForExistence(timeout: 30), "the stored draft, drawn offline")
    app.buttons["Apply Call the dentist"].tap()
    XCTAssertTrue(app.showsNotice("Not done · your text is kept", timeout: 60), "the notice")
    XCTAssertFalse(app.buttons["Undo"].exists, "nothing to undo")
    keepScreenshot("not done, offline", of: app)
    XCTAssertTrue(app.staticTexts["5 suggestions"].exists, "still a suggestion")
    XCTAssertFalse(app.line("Call the dentist").exists)
    app.terminate()
  }

  /// One action at a time (§13.8): while an apply is out (the server holds it 3 seconds) its row is dimmed and every
  /// other suggestion's buttons and the line's are disabled, so taps on them send nothing (a tap delivered to a
  /// disabled button is ignored, and the test holds either way).
  @MainActor
  func test_while_one_applies_the_others_are_held() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server, throughTheSlowProxy: true)
    let app = try open(server: try Wrapper.value("DAYTHREAD_SLOW_DRAFT_SERVER_URL"))
    let held = app.buttons["Apply Renew the passport"]
    XCTAssertTrue(held.isEnabled, "enabled before")

    app.buttons["Apply Call the dentist"].tap()
    // Out for 3 seconds: the held buttons and the dimmed row are seen before any notice.
    XCTAssertFalse(held.isEnabled, "another suggestion's button is disabled while the apply is out")
    XCTAssertFalse(app.buttons["Apply all"].isEnabled, "the line's Apply all too")
    keepScreenshot("applying, dimmed", of: app)
    app.buttons["Apply Renew the passport"].tap()
    app.buttons["Apply all"].tap()
    app.buttons["Skip Pack the charger"].tap()

    // The notice lives 8 seconds (`Skipped` 10): Undo is tapped as soon as it is there, the rest read afterwards.
    XCTAssertTrue(app.showsNotice("Applied", timeout: 30), "one applied, not five")
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.exists, "the notice offers Undo")
    undo.tap()
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30), "the notice")
    XCTAssertTrue(app.staticTexts["5 suggestions"].waitForExistence(timeout: 30), "nothing else was decided")
    for words in ["Renew the passport", "Pack the charger"] {
      XCTAssertTrue(suggestion(words, in: app).exists, "\(words) still a suggestion")
    }
    XCTAssertTrue(held.isEnabled, "enabled again once nothing is out")
    try await server.waitForDraftItems(["i1", "i2", "i3", "i4", "i5"], "open", on: Self.todayPage(today))
    app.terminate()
  }

  // MARK: While he types

  /// §13.6: a suggestion applied above the line he is in leaves in the update that brings its row, and the typed line
  /// stays where it is on the screen, with the keyboard up.
  @MainActor
  func test_the_typed_line_stays_through_an_apply() async throws {
    let server = try draftServer()
    putTheDraftBackWhenDone(on: server)
    let app = try open()

    XCTAssertTrue(app.waitForLine("Read a chapter"), "his line under Notes")
    app.line("Read a chapter").tapAtTheEnd()
    let typed = app.focusedLine
    XCTAssertTrue(typed.waitForExistence(timeout: 10), "the caret in his line")
    XCTAssertEqual(typed.value as? String, "Read a chapter")
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard up")
    // The list scrolls the caret into view over the keyboard's animation: read the frame once it holds.
    let settled = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in
        let first = typed.frame
        Thread.sleep(forTimeInterval: 0.5)
        return typed.frame == first
      }, object: nil)
    XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 15), .completed)
    let before = typed.frame

    // The lowest suggestion on the screen above his line.
    let above = ["Pack the charger", "Renew the passport", "Call the dentist", "Book the flights"]
      .map { app.buttons["Apply \($0)"] }
      .first { $0.exists && $0.isHittable && $0.frame.maxY <= before.minY }
    let apply = try XCTUnwrap(above, "a suggestion on the screen above the typed line")
    keepScreenshot("the keyboard up, suggestions above the typed line", of: app)
    apply.tap()

    // Undo is tapped as soon as the apply's notice offers it; the line is read once both updates are drawn (the row
    // brought in above it, then the suggestion back in its place), each of which must leave it where it was.
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.waitForExistence(timeout: 30), "applied")
    undo.tap()
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30))
    XCTAssertEqual(typed.frame.minY, before.minY, accuracy: 1, "his line where it was: \(typed.frame) against \(before)")
    XCTAssertTrue(app.keyboards.firstMatch.exists, "the keyboard still up")
    XCTAssertEqual(app.focusedLine.value as? String, "Read a chapter", "the caret still in his line")
    try await server.waitForDraftItems(["i1", "i2", "i3", "i4", "i5"], "open", on: Self.todayPage(try Wrapper.today()))
    app.terminate()
  }

  // MARK: How it looks

  /// Dark mode, and the largest accessibility text size, where each suggestion's buttons go under its words. The
  /// simulator's appearance is put back as it was.
  @MainActor
  func test_the_suggestions_in_dark_mode_and_at_the_largest_text_size() throws {
    let appearance = XCUIDevice.shared.appearance
    defer { XCUIDevice.shared.appearance = appearance }
    XCUIDevice.shared.appearance = .dark
    let dark = try open()
    keepScreenshot("the line and the suggestions, dark", of: dark)
    dark.terminate()
    XCUIDevice.shared.appearance = appearance

    let largest = XCUIApplication.daythread(server: try draftServer().base, store: Wrapper.storeName())
    largest.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    largest.launch()
    XCTAssertTrue(largest.staticTexts["5 suggestions"].waitForExistence(timeout: 30), "the line")
    let words = "Book the flights"
    let cell = largest.cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Suggestion, \(words)")).firstMatch
    for _ in 0..<4 where !(cell.exists && cell.isHittable) { largest.collectionViews.firstMatch.swipeUp() }
    XCTAssertTrue(cell.exists, "the suggestion")
    let apply = cell.buttons["Apply \(words)"]
    let shown = cell.staticTexts.matching(NSPredicate(format: "label == %@", words)).allElementsBoundByIndex
      .filter { $0.frame.width > 0 }
    let wordsBottom = try XCTUnwrap(shown.map(\.frame.maxY).max(), "the words")
    XCTAssertGreaterThanOrEqual(apply.frame.minY, wordsBottom - 1, "the buttons under the words: \(apply.frame)")
    XCTAssertLessThanOrEqual(cell.buttons["Skip \(words)"].frame.maxX, largest.windows.firstMatch.frame.maxX)
    keepScreenshot("the suggestions, largest text", of: largest)
    largest.terminate()
  }

  @MainActor
  func test_the_suggestions_in_landscape() throws {
    let app = try open()
    let line = app.buttons["Apply all"]
    let upright = app.windows.firstMatch.frame.width
    XCUIDevice.shared.orientation = .landscapeLeft
    let turned = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in app.windows.firstMatch.frame.width > upright && line.exists }, object: nil)
    if XCTWaiter.wait(for: [turned], timeout: 15) != .completed {
      throw XCTSkip("the simulator did not turn the app to landscape (its window is \(app.windows.firstMatch.frame.width) wide, \(upright) upright)")
    }
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = "the line and the suggestions, landscape"
    attachment.lifetime = .keepAlways
    add(attachment)
    app.terminate()
  }

  // MARK: Helpers

  /// `skipped Tue 11/24, Wed 11/25`: the days `Water the ferns` was skipped, as VoiceOver reads them.
  private static func skippedFull(_ today: Date) -> String {
    "skipped \(Words.shortLabel(today, adding: -4)), \(Words.shortLabel(today, adding: -3))"
  }

  private static func todayPage(_ today: Date) -> String { "day:\(Words.iso(today))" }

  @MainActor
  private func draftServer() throws -> SeededServer {
    SeededServer(base: try Wrapper.value("DAYTHREAD_DRAFT_SERVER_URL"))
  }

  /// The app on the draft's server (or `server`, the same world through the slow proxy), today's draft drawn.
  @MainActor
  @discardableResult
  private func open(server: String? = nil, store: String = Wrapper.storeName()) throws -> XCUIApplication {
    let app = XCUIApplication.daythread(server: try server ?? draftServer().base, store: store)
    app.launch()
    XCTAssertTrue(app.buttons[dayHeader(try Wrapper.today())].waitForExistence(timeout: 30), "today's title")
    XCTAssertTrue(app.staticTexts["5 suggestions"].waitForExistence(timeout: 30), "today's draft")
    return app
  }

  /// The suggestion VoiceOver reads as `Suggestion, <label>`.
  @MainActor
  private func suggestion(_ label: String, in app: XCUIApplication) -> XCUIElement {
    app.cells.matching(NSPredicate(format: "label == %@", "Suggestion, \(label)")).firstMatch
  }

  /// The page's cells as the list orders them, each by its accessibility label, from the one labelled `first` to the
  /// one labelled `last`.
  @MainActor
  private func cellLabels(in app: XCUIApplication, from first: String, to last: String) throws -> [String] {
    let list = try app.collectionViews.firstMatch.snapshot()
    let labels = list.children.filter { $0.elementType == .cell }.map(\.label)
    let start = try XCTUnwrap(labels.firstIndex(of: first), "no cell \(first) in \(labels)")
    let end = try XCTUnwrap(labels[start...].firstIndex(of: last), "no cell \(last) after \(first) in \(labels)")
    return Array(labels[start...end])
  }

  /// The words of the row's marks line as drawn, under the words of the line with these words.
  @MainActor
  private func marks(of words: String, in app: XCUIApplication) throws -> String? {
    XCTAssertTrue(app.waitForLine(words), "the row \"\(words)\"")
    let predicate = NSPredicate(
      format: "elementType == %d AND value == %@", XCUIElement.ElementType.textView.rawValue, words)
    let cell = app.cells.containing(predicate).firstMatch
    let texts = cell.staticTexts.allElementsBoundByIndex
      .filter { $0.exists && $0.label != words }
      .sorted { $0.frame.minY < $1.frame.minY }
    return texts.isEmpty ? nil : texts.map(\.label).joined(separator: "\n")
  }

  /// When the test ends, has the server put today's draft back as seeded, if anything the test did is left in it, and
  /// reads it back until all five are open. The app is ended first, so nothing it still has out lands after the
  /// restore; with `throughTheSlowProxy` the restore also waits until the proxy holds no command and has no command on
  /// its way to the server. If it cannot say, that is a failure of the test, and the draft is still put back.
  private func putTheDraftBackWhenDone(on server: SeededServer, throughTheSlowProxy: Bool = false) {
    addTeardownBlock { @MainActor in
      XCUIApplication().terminate()
      if throughTheSlowProxy {
        do {
          try await SeededServer(base: try Wrapper.value("DAYTHREAD_SLOW_DRAFT_SERVER_URL")).waitUntilIdle()
        } catch {
          XCTFail("the slow proxy did not say it was idle: \(error)")
        }
      }
      let today = try Wrapper.today()
      try await server.reopenTodaysDraft(today: today)
      try await server.waitForDraftItems(["i1", "i2", "i3", "i4", "i5"], "open", on: Self.todayPage(today))
    }
  }

  /// The screen as it is now, kept in the test's results under `name` (the evidence of `tests/evidence/`).
  @MainActor
  private func keepScreenshot(_ name: String, of app: XCUIApplication) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}

extension XCUIApplication {
  /// Whether a notice with these words is on the screen now: words outside the page's rows (`showsNotice`, without
  /// the wait).
  fileprivate func noticeIsShown(_ words: String) -> Bool {
    let everywhere = staticTexts.matching(NSPredicate(format: "label == %@", words))
    let inRows = collectionViews.firstMatch.staticTexts.matching(NSPredicate(format: "label == %@", words))
    return everywhere.count > inRows.count
  }
}

extension SeededServer {
  /// The items of the draft of the day page `pageId` as the server stores them.
  fileprivate func draftItems(on pageId: String) async throws -> [[String: Any]] {
    let document = try await document(of: "draft:\(pageId)")
    let draft = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(document.utf8)) as? [String: Any])
    return try XCTUnwrap(draft["items"] as? [[String: Any]])
  }

  /// Waits up to `timeout` seconds for every one of the draft's items `ids` to be in `state` on the server.
  fileprivate func waitForDraftItems(
    _ ids: [String], _ state: String, on pageId: String, timeout: TimeInterval = 10, file: StaticString = #filePath,
    line: UInt = #line
  ) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    var last: [String: String] = [:]
    repeat {
      let items = try await draftItems(on: pageId)
      last = Dictionary(
        uniqueKeysWithValues: items.compactMap { item in
          (item["id"] as? String).map { ($0, item["state"] as? String ?? "") }
        })
      if ids.allSatisfy({ last[$0] == state }) { return }
      try await Task.sleep(nanoseconds: 200_000_000)
    } while Date() < deadline
    XCTFail("the server's draft items, not all \(state): \(last)", file: file, line: line)
  }

  /// Puts today's draft back as seeded: an apply left in it undone by the server's `undo` of the operation that
  /// applied it (each item names it, `by`), a skip reopened as the notice's Undo does (`reopen-draft`, with the day
  /// each skipped to-do is planned on).
  fileprivate func reopenTodaysDraft(today: Date) async throws {
    let pageId = "day:\(Words.iso(today))"
    let items = try await draftItems(on: pageId)
    let applied = Set(items.filter { $0["state"] as? String == "applied" }.compactMap { $0["by"] as? String })
    for operation in applied {
      try await send(["type": "undo", "targetOperationId": operation])
    }
    let skipped = Dictionary(grouping: items.filter { $0["state"] as? String == "skipped" }) { $0["by"] as? String ?? "" }
    let workspace = try await workspace().workspace
    let tasks = try XCTUnwrap(workspace["tasks"] as? [[String: Any]])
    for (operation, group) in skipped where !operation.isEmpty {
      var seen: [String: Any] = [:]
      for item in group {
        guard let id = item["id"] as? String, let taskId = item["taskId"] as? String else { continue }
        let title = tasks.first { $0["id"] as? String == taskId }?["title"] as? String ?? ""
        seen[id] = try await plannedDay(of: title) ?? NSNull()
      }
      try await send([
        "type": "reopen-draft", "pageId": pageId, "itemIds": group.compactMap { $0["id"] as? String },
        "skippedBy": operation, "seen": seen,
      ])
    }
  }
}
