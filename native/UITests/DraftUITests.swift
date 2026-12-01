import Synchronization
import XCTest

/// The day draft (`native-phase-1.md` §13, slices 1d.2a and 1d.2b): the draft's line under the title and each open
/// suggestion as a row of today's page, with its `checkmark` and `xmark`, on the draft's own seeded server
/// (`native/scripts/ui-test.sh`, port 3744; 3745 is the same server with each command held 3 seconds). Today's draft is
/// written by hand there: `Water the ferns` (no anchor, skipped four and three days ago), then `Book the flights`
/// (filling the template's empty to-do, drawn in its place), `Call the dentist`, `Renew the passport` (a new to-do) and
/// `Pack the charger` (a bullet); and `Fix the bike` under the fold `1 more open`. Each test that acts ends with its
/// `Undo`, or has the server put the draft back when it ends, so every test meets the seed as it was: `5 suggestions`
/// and `1 more open`. Today is the server's, read from the wrapper.
final class DraftUITests: XCTestCase {
  /// Nothing listens on the discard port, so the app is offline.
  private static let noServer = "http://127.0.0.1:9"
  /// What an empty row's cell reads as: the zero-width space the list gives a line with no words.
  private static let emptyRow = "\u{200B}"
  private static let moreOpen = "1 more open"
  private static let fixTheBike = "Fix the bike"
  private static let allItems = ["i1", "i2", "i3", "i4", "i5"]

  /// The first test whose restore found a move the server could no longer undo, and what it said: the seed is changed
  /// for the rest of the run (no command clears a move's `until` once the undo slot holds something else), so every
  /// later test of the class would meet a draft that is not the seed and fail for that one cause. Set once.
  private static let seedChangedBy = Mutex<String?>(nil)

  private struct SeedChanged: Error, CustomStringConvertible {
    let first: String
    var description: String {
      "not run against a changed seed: \(first). Run native/scripts/ui-test.sh again: it seeds the servers afresh"
    }
  }

  override func setUpWithError() throws {
    continueAfterFailure = false
    if let first = Self.seedChangedBy.withLock({ $0 }) { throw SeedChanged(first: first) }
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
    // it); one that fills the empty to-do in that row's place (no empty row is drawn), and those after it, in the
    // draft's order; then `N more open`, at the end of the planning part, after the suggestions there.
    let made = Words.shortLabel(today, adding: -8)
    XCTAssertEqual(
      try cellLabels(in: app, from: "TODO", to: "Events"),
      [
        "TODO",
        "Suggestion, Water the ferns, \(Self.skippedFull(today))",
        "Suggestion, Book the flights, \(made)",
        "Suggestion, Call the dentist, \(made)",
        "Suggestion, Renew the passport",
        "Suggestion, Pack the charger",
        Self.moreOpen,
        "Events",
      ])
    // Shown under the words: the age, or the skipped days in their short form.
    XCTAssertTrue(suggestion("Book the flights, \(made)", in: app).staticTexts[made].exists, "the age")
    // `skipped Wed, Thu · Another day`: the small text holds the days, the dot and the place kept for the button (a clear
    // attachment); `Another day` is the button drawn over that place, on the small text's line after the days.
    let skippedShort = "skipped \(Words.weekday(today, adding: -4)), \(Words.weekday(today, adding: -3))"
    let ferns = suggestion("Water the ferns, \(Self.skippedFull(today))", in: app)
    let smallText = ferns.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", skippedShort)).firstMatch
    XCTAssertTrue(smallText.exists, "the skipped days, short")
    // UI automation reads the attachment as nothing: the label ends in the dot and its no-break space.
    XCTAssertEqual(
      smallText.label.trimmingCharacters(in: .whitespaces), "\(skippedShort) \u{00B7}", "the days, then the dot")
    let anotherDay = ferns.buttons[Self.anotherDay]
    XCTAssertTrue(anotherDay.exists, "Another day")
    let onItsLine = waitUntil(timeout: 5) {
      let place = smallText.frame
      let button = anotherDay.frame
      // Its touch area is grown to 44 points around the title, so it covers the line rather than sits in it.
      return button.minY <= place.midY && button.maxY >= place.midY && button.minX > place.minX + 40
    }
    XCTAssertTrue(onItsLine, "Another day on the small text's line, after the days: \(anotherDay.frame) \(smallText.frame)")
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
    // In the place of the empty to-do it fills, which is not read at all.
    XCTAssertEqual(
      after("Suggestion, Book the flights, \(made)"), "Suggestion, Water the ferns, \(Self.skippedFull(today))",
      "in the empty to-do's place")
    XCTAssertFalse(labels.contains(Self.emptyRow), "no empty row is read between TODO and Events: \(labels)")
    XCTAssertEqual(after("Suggestion, Call the dentist, \(made)"), "Suggestion, Book the flights, \(made)")
    XCTAssertEqual(after("Suggestion, Renew the passport"), "Suggestion, Call the dentist, \(made)")
    XCTAssertEqual(after("Suggestion, Pack the charger"), "Suggestion, Renew the passport")
    XCTAssertEqual(after(Self.moreOpen), "Suggestion, Pack the charger", "the fold after the last suggestion")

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

  /// §13.6: suggestions that become ready while he types wait behind `Suggestions ready · Show`, and no suggestion is
  /// drawn while they wait; `Show` draws them, his line staying where it is.
  @MainActor
  func test_suggestions_arriving_while_he_types_are_held_until_show() async throws {
    let server = try draftServer()
    putTheDraftBackWhenDone(on: server)
    let typing = try await typeUntilTheSuggestionsAreHeld(on: server)
    let (app, typed) = (typing.app, typing.line)

    keepScreenshot("suggestions ready, show, with the keyboard up", of: app)
    // A key just before `Show`, so that the three quiet seconds cannot release them first; the frame read after it.
    typed.typeText("s")
    let before = typed.frame
    app.buttons["Show"].tap()

    guard anySuggestion(in: app).waitForExistence(timeout: 10) else {
      return failKeepingTheScreen("Show drew no suggestion", of: app)
    }
    XCTAssertFalse(app.staticTexts["Suggestions ready"].exists)
    XCTAssertEqual(typed.frame.minY, before.minY, accuracy: 1, "his line where it was: \(typed.frame) against \(before)")
    XCTAssertTrue(app.keyboards.firstMatch.exists, "the keyboard still up")
    try await takeOutWhatHeTyped(typing, on: server)
    try expectTheLineCountsFive(in: app)
    app.terminate()
  }

  /// §13.6: held suggestions show once he has not typed for 3 seconds.
  @MainActor
  func test_held_suggestions_show_after_three_quiet_seconds() async throws {
    let server = try draftServer()
    putTheDraftBackWhenDone(on: server)
    let typing = try await typeUntilTheSuggestionsAreHeld(on: server)
    let app = typing.app

    guard anySuggestion(in: app).waitForExistence(timeout: 10) else {
      return failKeepingTheScreen("not shown 10 seconds after the last key", of: app)
    }
    XCTAssertFalse(app.buttons["Show"].exists)
    XCTAssertTrue(app.keyboards.firstMatch.exists, "the keyboard still up")
    try await takeOutWhatHeTyped(typing, on: server)
    try expectTheLineCountsFive(in: app)
    app.terminate()
  }

  /// The line, read at the top of the page: once they are drawn above his line, the page moves up under it, so the
  /// header that holds the line has left the screen. Scrolling there puts the keyboard away.
  @MainActor
  private func expectTheLineCountsFive(in app: XCUIApplication) throws {
    app.scrollToTheTop()
    XCTAssertTrue(app.staticTexts["5 suggestions"].waitForExistence(timeout: 10), "the line counts the five")
    XCTAssertEqual(
      try cellLabels(in: app, from: "TODO", to: "Events").filter { $0.hasPrefix("Suggestion, ") }.count, 5,
      "five drawn")
  }

  /// §13.5, at the top of the page: the caret in the empty to-do the draft fills keeps that row on the page, the
  /// suggestion drawn after it; once the caret leaves it for a line below, the row is taken out and the suggestion is in
  /// its place, and the line he moved to goes up by that row, not animated (Corrections). It is the only suggestion
  /// open, so `Events` is above the keyboard with the page at its top. The screenshots just before the tap and
  /// just after, and how far `Events` moved, are for the owner's judgement.
  @MainActor
  func test_the_caret_leaving_the_slot_the_draft_fills() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    let page = Self.todayPage(today)
    let made = Words.shortLabel(today, adding: -8)
    let fill = "Suggestion, Book the flights, \(made)"
    putTheDraftBackWhenDone(on: server)
    // `Book the flights` skipped on its own (so its skip can be reopened alone), the four others too.
    try await server.send(["type": "skip-draft", "pageId": page, "itemIds": ["i1"]])
    try await server.send(["type": "skip-draft", "pageId": page, "itemIds": ["i2", "i3", "i4", "i5"]])
    let app = XCUIApplication.daythread(server: server.base, store: Wrapper.storeName())
    app.launch()
    XCTAssertTrue(fold(in: app).waitForExistence(timeout: 30), "nothing open but the fold")
    guard let slot = app.lines.first(where: { ($0.value as? String ?? "").isEmpty }) else {
      return failKeepingTheScreen("no empty to-do under TODO", of: app)
    }
    slot.tap()
    XCTAssertTrue(app.focusedLine.waitForExistence(timeout: 10), "the caret in the empty to-do")
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard up")

    // `Book the flights` reopened on the server; the app learns of it when it becomes active again, as it refreshes.
    let items = try await server.draftItems(on: page)
    let skippedBy = try XCTUnwrap(items.first { $0["id"] as? String == "i1" }?["by"] as? String)
    let planned: Any = try await server.plannedDay(of: "Book the flights") ?? NSNull()
    try await server.send([
      "type": "reopen-draft", "pageId": page, "itemIds": ["i1"], "skippedBy": skippedBy, "seen": ["i1": planned],
    ])
    XCUIDevice.shared.press(.home)
    app.activate()
    guard app.staticTexts["1 suggestion"].waitForExistence(timeout: 30) else {
      return failKeepingTheScreen("the fill did not come back", of: app)
    }
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the keyboard up")
    XCTAssertEqual(
      try cellLabels(in: app, from: "TODO", to: "Events"),
      ["TODO", Self.emptyRow, fill, Self.moreOpen, "Events"], "the row he is in stays, the fill after it")
    XCTAssertEqual(app.focusedLine.value as? String ?? "", "", "the caret still in it")

    let events = app.line("Events")
    guard events.exists, events.isHittable else {
      return failKeepingTheScreen("Events is under the keyboard", of: app)
    }
    let before = events.frame
    keepScreenshot("the caret in the empty to-do, the fill after it", of: app)
    events.tapAtTheEnd()
    keepScreenshot("right after the caret left the empty to-do", of: app)
    // Found again by its words: the slot gone, an element bound by its place would be another line.
    let after = app.line("Events").frame
    let moved = XCTAttachment(
      string: "Events: \(before) before the tap, \(after) right after (\(after.minY - before.minY) points)")
    moved.name = "how far the line tapped moved"
    moved.lifetime = .keepAlways
    add(moved)

    XCTAssertEqual(
      try cellLabels(in: app, from: "TODO", to: "Events"), ["TODO", fill, Self.moreOpen, "Events"],
      "the empty to-do taken out once the caret left it, the fill in its place")
    XCTAssertEqual(app.focusedLine.value as? String, "Events", "the caret in the line tapped")
    XCTAssertTrue(app.keyboards.firstMatch.exists, "the keyboard still up")
    app.terminate()
  }

  // MARK: N more open

  /// §13.5, §13.8: the fold opens to the to-do the draft lists but does not place; its `plus` plans it for today
  /// (`Added`, with `Undo`), and `Undo` puts it back under the fold. The fold's tap and the `plus` are real touches.
  @MainActor
  func test_n_more_open_then_add_then_undo() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    undoTheAddWhenDone(on: server)
    let app = try open()

    let theFold = fold(in: app)
    XCTAssertTrue(theFold.exists, "the fold")
    XCTAssertFalse(app.buttons["Add \(Self.fixTheBike) to today"].exists, "folded when the page opens")
    theFold.tap()
    let made = Words.shortLabel(today, adding: -8)
    XCTAssertTrue(
      openRow("\(Self.fixTheBike), \(made)", in: app).waitForExistence(timeout: 10), "its row, read with no word before it")
    let add = app.buttons["Add \(Self.fixTheBike) to today"]
    XCTAssertTrue(add.exists, "its plus")
    add.tap()

    // The notice lives 8 seconds: Undo is tapped as soon as the row is seen; the rest is read afterwards.
    XCTAssertTrue(app.showsNotice("Added", timeout: 30), "the notice")
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.exists, "the notice offers Undo")
    XCTAssertTrue(app.line(Self.fixTheBike).waitForExistence(timeout: 4), "a row of it on the page")
    undo.tap()

    XCTAssertTrue(app.showsNotice("Undone", timeout: 30), "the notice")
    XCTAssertTrue(fold(in: app).waitForExistence(timeout: 30), "back under the fold")
    XCTAssertFalse(app.line(Self.fixTheBike).exists, "its row gone")
    try await server.waitForPlannedDay(of: Self.fixTheBike, nil, timeout: 30)
    app.terminate()
  }

  /// `Added` with `Undo`, kept as a screenshot: the to-do's row on the page, and the fold gone with its only to-do.
  @MainActor
  func test_n_more_open_add() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    undoTheAddWhenDone(on: server)
    let app = try open()

    keepScreenshot("1 more open, folded", of: app)
    fold(in: app).tap()
    let add = app.buttons["Add \(Self.fixTheBike) to today"]
    XCTAssertTrue(add.waitForExistence(timeout: 10), "open")
    keepScreenshot("1 more open, open", of: app)
    add.tap()

    XCTAssertTrue(app.showsNotice("Added", timeout: 30), "the notice")
    XCTAssertTrue(app.buttons["Undo"].exists, "with Undo")
    keepScreenshot("added, with undo", of: app)
    XCTAssertTrue(app.line(Self.fixTheBike).waitForExistence(timeout: 10), "a row of it on the page")
    XCTAssertFalse(fold(in: app).exists, "the fold leaves with its only to-do")
    XCTAssertTrue(app.staticTexts["5 suggestions"].exists, "the suggestions stay")
    try await server.waitForPlannedDay(of: Self.fixTheBike, Words.iso(today), timeout: 30)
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

  // MARK: Moving (1d.3b)

  /// §14.6: `Another day` at the end of `Water the ferns`' small text, tapped where it is drawn, opens its menu (`Move
  /// to`, the days, `Pick date…`, and no other day); its first day (on a Sunday, when it holds `Pick date…` alone,
  /// tomorrow in the calendar) sends `move-draft`, the suggestion leaves with the answer and the server holds it moved,
  /// `Moved to …` offers `Undo`, and the Undo brings the suggestion back as it was.
  @MainActor
  func test_another_day_opens_its_menu_by_a_real_touch_and_moves_then_undo() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let app = try open()
    let ferns = suggestion("Water the ferns, \(Self.skippedFull(today))", in: app)
    let anotherDay = ferns.buttons[Self.anotherDay]
    XCTAssertTrue(anotherDay.exists, "Another day, a button in its cell")

    anotherDay.tap()
    // No notice runs yet: the whole menu is read, in order, before the choice.
    guard menuShows(Self.moveTo, Self.menuItems(today), in: app) else {
      return failKeepingTheScreen("a real touch of Another day opened no menu, or not these items", of: app)
    }
    let chosen = try chooseTheFirstDay(today, inTheMenuTitled: Self.moveTo, in: app)

    // The notice lives 8 seconds: one read of the server (a local answer, well under a second), then Undo; the rest
    // is read afterwards.
    XCTAssertTrue(app.showsNotice("Moved to \(Words.longLabel(today, adding: chosen))", timeout: 30), "the notice")
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.exists, "with Undo")
    let movedTo = try await server.until(of: "i3", on: Self.todayPage(today))
    XCTAssertEqual(movedTo, Words.iso(today, adding: chosen), "the server holds the move")
    XCTAssertTrue(ferns.waitForNonExistence(timeout: 2), "the suggestion leaves with the answer")
    undo.tap()

    XCTAssertTrue(app.showsNotice("Undone", timeout: 30), "the notice")
    XCTAssertTrue(ferns.waitForExistence(timeout: 30), "the suggestion back")
    XCTAssertTrue(ferns.buttons[Self.anotherDay].exists, "with its Another day")
    try await server.waitForDraftItems(["i3"], "open", on: Self.todayPage(today))
    try await server.waitForPlannedDay(of: "Water the ferns", Words.iso(today, adding: -8))
    app.terminate()
  }

  /// §14.5: `Move to` in the `Skipped` notice, tapped at once, opens its menu; its first day (on a Sunday tomorrow in
  /// the calendar) sends `snooze-draft`, the server holds it moved, and the notice says `Moved to …`; its Undo brings
  /// `Skipped` back with `Move to` and its own Undo, which reopens. The menu's whole order is read by the `Another day`
  /// test, where no notice's time runs.
  @MainActor
  func test_move_to_in_the_skipped_notice_by_a_real_touch_then_undo_twice() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let app = try open()

    // Every step until the last Undo happens while a notice shows (10 s, then 8, then 10): nothing waits before it.
    app.buttons["Skip Call the dentist"].tap()
    let moveTo = app.buttons[Self.moveTo]
    XCTAssertTrue(moveTo.waitForExistence(timeout: 30), "the Skipped notice's Move to")
    moveTo.tap()
    let chosen = try chooseTheFirstDay(today, inTheMenuTitled: Self.moveTo, in: app)

    XCTAssertTrue(app.showsNotice("Moved to \(Words.longLabel(today, adding: chosen))", timeout: 30), "the notice")
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.exists, "with Undo")
    let movedTo = try await server.until(of: "i2", on: Self.todayPage(today))
    XCTAssertEqual(movedTo, Words.iso(today, adding: chosen), "the server holds the move")
    undo.tap()
    XCTAssertTrue(app.showsNotice("Skipped", timeout: 30), "the move's Undo brings Skipped back")
    XCTAssertTrue(app.buttons[Self.moveTo].exists, "with Move to")
    let reopen = app.buttons["Undo"]
    XCTAssertTrue(reopen.exists, "and its Undo")
    reopen.tap()

    XCTAssertTrue(app.showsNotice("Undone", timeout: 30), "the notice")
    XCTAssertTrue(
      suggestion("Call the dentist, \(Words.shortLabel(today, adding: -8))", in: app).waitForExistence(timeout: 30),
      "the suggestion back")
    try await server.waitForDraftItems(["i2"], "open", on: Self.todayPage(today))
    try await server.waitForPlannedDay(of: "Call the dentist", Words.iso(today, adding: -8))
    app.terminate()
  }

  /// §14.5, a shared snooze: `Dismiss` skips all five, and `Move to` moves the three that are to-dos with one
  /// `snooze-draft` (`i4` is a new to-do with no to-do yet, `i5` a bullet: lines, left as they are). The seed plans the
  /// three eight days back and nothing changes them meanwhile, so all three move and none changed elsewhere: the menu is
  /// titled `Move 3 to-dos to` and the notice says `Moved 3 to …`. The move is left standing: the teardown undoes its one
  /// operation once for the three items and reopens the five.
  @MainActor
  func test_dismiss_then_move_to_moves_the_three_to_dos_with_one_snooze() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    let page = Self.todayPage(today)
    putTheDraftBackWhenDone(on: server)
    let app = try open()

    // From the tap of `Dismiss` to the day chosen, everything happens inside the notice's 10 seconds: no wait before it.
    app.buttons["Dismiss"].tap()
    let moveTo = app.buttons[Self.moveTo]
    XCTAssertTrue(moveTo.waitForExistence(timeout: 30), "the Skipped 5 notice's Move to")
    moveTo.tap()
    let chosen = try chooseTheFirstDay(today, inTheMenuTitled: "Move 3 to-dos to", in: app)

    XCTAssertTrue(app.showsNotice("Moved 3 to \(Words.longLabel(today, adding: chosen))", timeout: 30), "the count form")
    XCTAssertTrue(app.buttons["Undo"].exists, "with Undo")
    let items = try await server.draftItems(on: page)
    let movedToByItem = Dictionary(uniqueKeysWithValues: items.compactMap { item in
      (item["id"] as? String).map { ($0, item["until"] as? String ?? "none") }
    })
    let day = Words.iso(today, adding: chosen)
    XCTAssertEqual(movedToByItem, ["i1": day, "i2": day, "i3": day, "i4": "none", "i5": "none"], "the three to-dos moved, one operation")
    let by = Set(items.filter { $0["until"] is String }.compactMap { $0["by"] as? String })
    XCTAssertEqual(by.count, 1, "one snooze moved the three: \(by)")
    app.terminate()
  }

  /// §14.4: `Pick date…` of `Another day` opens the calendar's sheet; swiped down, it goes and nothing is sent.
  @MainActor
  func test_pick_date_from_another_day_opens_the_calendar_and_a_swipe_down_sends_nothing() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let app = try open()
    let ferns = suggestion("Water the ferns, \(Self.skippedFull(today))", in: app)

    ferns.buttons[Self.anotherDay].tap()
    let pick = app.buttons[Self.pickDate]
    XCTAssertTrue(pick.waitForExistence(timeout: 10), "the menu")
    pick.tap()
    try swipeTheCalendarDown(in: app)

    XCTAssertFalse(anyNoticeAppears(in: app, within: 3), "nothing was sent: no notice")
    XCTAssertTrue(ferns.exists, "the suggestion stays")
    try await server.waitForDraftItems(["i3"], "open", on: Self.todayPage(today))
    try await server.waitForPlannedDay(of: "Water the ferns", Words.iso(today, adding: -8))
    let movedTo = try await server.draftItems(on: Self.todayPage(today)).first { $0["id"] as? String == "i3" }?["until"]
    XCTAssertNil(movedTo, "not moved")
    app.terminate()
  }

  /// §14.5: `Pick date…` of `Move to`, tomorrow tapped in the calendar (the first day it allows): the sheet goes, the
  /// move is sent, `Moved to …`; Undo, `Skipped`; Undo, `Undone`.
  @MainActor
  func test_pick_date_from_move_to_then_a_day_in_the_calendar() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let app = try open()

    app.buttons["Skip Call the dentist"].tap()
    let moveTo = app.buttons[Self.moveTo]
    XCTAssertTrue(moveTo.waitForExistence(timeout: 30), "the Skipped notice's Move to")
    moveTo.tap()
    let pick = app.buttons[Self.pickDate]
    XCTAssertTrue(pick.waitForExistence(timeout: 10), "the menu")
    pick.tap()
    // Sent once the calendar has closed, even when the Skipped notice has timed out meanwhile.
    try calendarDay(today, adding: 1, in: app).tap()
    XCTAssertTrue(
      waitUntil(timeout: 10) { !app.buttons["Next Month"].exists }, "the calendar's sheet goes")

    XCTAssertTrue(app.showsNotice("Moved to \(Words.longLabel(today, adding: 1))", timeout: 30), "the notice")
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.exists, "with Undo")
    // One read of the server inside the notice's 8 seconds, as in the menu's tests.
    let movedTo = try await server.until(of: "i2", on: Self.todayPage(today))
    XCTAssertEqual(movedTo, Words.iso(today, adding: 1), "the server holds the move")
    undo.tap()
    XCTAssertTrue(app.showsNotice("Skipped", timeout: 30), "the move's Undo brings Skipped back")
    let reopen = app.buttons["Undo"]
    XCTAssertTrue(reopen.exists, "with its Undo")
    reopen.tap()
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30), "the notice")
    try await server.waitForDraftItems(["i2"], "open", on: Self.todayPage(today))
    try await server.waitForPlannedDay(of: "Call the dentist", Words.iso(today, adding: -8))
    app.terminate()
  }

  /// §14.5: the calendar of `Move to` swiped down after the `Skipped` notice's own 10 seconds have run out: the same
  /// notice is shown again, with `Move to` and `Undo`, and its Undo reopens.
  @MainActor
  func test_a_cancelled_calendar_from_move_to_shows_skipped_again() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let app = try open()

    app.buttons["Skip Call the dentist"].tap()
    let moveTo = app.buttons[Self.moveTo]
    XCTAssertTrue(moveTo.waitForExistence(timeout: 30), "the Skipped notice's Move to")
    let skipped = Date()
    moveTo.tap()
    let pick = app.buttons[Self.pickDate]
    XCTAssertTrue(pick.waitForExistence(timeout: 10), "the menu")
    pick.tap()
    XCTAssertTrue(app.buttons["Next Month"].waitForExistence(timeout: 10), "the calendar")
    // Past the first notice's 10 seconds (counted from before it was seen), so a Skipped seen after the swipe can only
    // be the one the cancel shows again.
    try await Task.sleep(nanoseconds: UInt64(max(0, skipped.addingTimeInterval(11).timeIntervalSinceNow) * 1e9))
    try swipeTheCalendarDown(in: app)

    let shownAgain = waitUntil(timeout: 10) {
      app.noticeIsShown("Skipped") && app.buttons[Self.moveTo].exists && app.buttons["Undo"].exists
    }
    guard shownAgain else { return failKeepingTheScreen("no Skipped after the calendar was cancelled", of: app) }
    app.buttons["Undo"].tap()
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30), "the notice")
    try await server.waitForDraftItems(["i2"], "open", on: Self.todayPage(today))
    app.terminate()
  }

  /// §14.5: a menu of `Move to` left open goes with its notice when the notice's time runs out, and nothing is sent.
  @MainActor
  func test_the_skipped_notice_takes_its_menu_with_it_when_its_time_runs_out() async throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let app = try open()

    app.buttons["Skip Call the dentist"].tap()
    let moveTo = app.buttons[Self.moveTo]
    XCTAssertTrue(moveTo.waitForExistence(timeout: 30), "the Skipped notice's Move to")
    moveTo.tap()
    // Its title and first item only (two queries a pass): the notice's time runs.
    let items = Self.menuItems(today)
    guard waitUntil(timeout: 10, { app.staticTexts[Self.moveTo].exists && app.buttons[items[0]].exists }) else {
      return failKeepingTheScreen("a real touch of Move to opened no menu", of: app)
    }

    let gone = waitUntil(timeout: 15) {
      !app.noticeIsShown("Skipped") && !items.contains { app.buttons[$0].exists }
    }
    guard gone else { return failKeepingTheScreen("the menu outlived its notice", of: app) }
    let dentist = try await server.draftItems(on: Self.todayPage(today)).first { $0["id"] as? String == "i2" }
    XCTAssertEqual(dentist?["state"] as? String, "skipped", "skipped, as it was")
    XCTAssertNil(dentist?["until"], "not moved")
    app.terminate()
  }

  /// What the moves look like, for a person to judge: `Water the ferns` with `Another day`, its menu, the calendar
  /// from it; the `Skipped` notice with `Move to`, its menu, the calendar from it, and `Moved to …` with `Undo`. Each
  /// screenshot is the last step that needs its notice.
  @MainActor
  func test_moving_as_it_looks() throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    // In light mode whatever the simulator was left in; put back as it was.
    let appearance = XCUIDevice.shared.appearance
    defer { XCUIDevice.shared.appearance = appearance }
    XCUIDevice.shared.appearance = .light
    let app = try open()
    keepScreenshot("Water the ferns with Another day", of: app)

    suggestion("Water the ferns, \(Self.skippedFull(today))", in: app).buttons[Self.anotherDay].tap()
    XCTAssertTrue(app.buttons[Self.pickDate].waitForExistence(timeout: 10), "the menu")
    keepScreenshot("Another day's menu", of: app)
    app.buttons[Self.pickDate].tap()
    XCTAssertTrue(app.buttons["Next Month"].waitForExistence(timeout: 10), "the calendar")
    keepScreenshot("the calendar from Another day", of: app)
    try swipeTheCalendarDown(in: app)

    app.buttons["Skip Call the dentist"].tap()
    XCTAssertTrue(app.showsNotice("Skipped", timeout: 30), "the notice")
    XCTAssertTrue(app.buttons[Self.moveTo].exists, "with Move to")
    keepScreenshot("Skipped with Move to", of: app)

    app.buttons["Skip Book the flights"].tap()
    let moveTo = app.buttons[Self.moveTo]
    XCTAssertTrue(waitUntil(timeout: 30) { !app.staticTexts["4 suggestions"].exists && moveTo.exists })
    moveTo.tap()
    XCTAssertTrue(app.buttons[Self.pickDate].waitForExistence(timeout: 10), "the notice's menu")
    keepScreenshot("Move to's menu", of: app)
    app.buttons[Self.pickDate].tap()
    let tomorrow = try calendarDay(today, adding: 1, in: app)
    keepScreenshot("the calendar from Move to", of: app)
    tomorrow.tap()
    XCTAssertTrue(app.showsNotice("Moved to \(Words.longLabel(today, adding: 1))", timeout: 30), "the notice")
    keepScreenshot("Moved to with Undo", of: app)
    app.terminate()
  }

  /// The `Skipped` notice with `Move to` in dark mode; at the largest text size, in light mode as the default size's
  /// screenshots are, `Water the ferns`' whole row above the tab bar (its words, its small text, `Another day` under it
  /// inside the cell, its checkmark and xmark), and the notice's words, `Move to` and `Undo` one under the other, each
  /// starting where the words do. The simulator's appearance is put back as it was.
  @MainActor
  func test_moving_in_dark_mode_and_at_the_largest_text_size() throws {
    let server = try draftServer()
    let today = try Wrapper.today()
    putTheDraftBackWhenDone(on: server)
    let appearance = XCUIDevice.shared.appearance
    defer { XCUIDevice.shared.appearance = appearance }
    XCUIDevice.shared.appearance = .dark
    let dark = try open()
    dark.buttons["Skip Call the dentist"].tap()
    XCTAssertTrue(dark.showsNotice("Skipped", timeout: 30), "the notice")
    keepScreenshot("Skipped with Move to, dark", of: dark)
    dark.terminate()
    XCUIDevice.shared.appearance = .light

    let largest = XCUIApplication.daythread(server: server.base, store: Wrapper.storeName())
    largest.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    largest.launch()
    XCTAssertTrue(largest.staticTexts["4 suggestions"].waitForExistence(timeout: 30), "the line")
    let ferns = suggestion("Water the ferns, \(Self.skippedFull(today))", in: largest)
    XCTAssertTrue(bringWhole(ferns, in: largest), "the whole row between the top of the list and the tab bar: \(ferns.frame)")
    let anotherDay = ferns.buttons[Self.anotherDay]
    let small = ferns.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "skipped ")).firstMatch
    let placed = waitUntil(timeout: 5) {
      anotherDay.frame.minY >= small.frame.minY && ferns.frame.contains(anotherDay.frame)
        && ferns.frame.contains(ferns.buttons["Apply Water the ferns"].frame)
        && ferns.frame.contains(ferns.buttons["Skip Water the ferns"].frame)
    }
    XCTAssertTrue(
      placed, "Another day in the small text's last lines, it and both buttons inside the cell: \(anotherDay.frame) "
        + "\(small.frame) in \(ferns.frame)")
    keepScreenshot("Water the ferns with Another day, largest text", of: largest)

    // The row on the screen, whole, is the one whose xmark can be touched here.
    largest.buttons["Skip Water the ferns"].tap()
    XCTAssertTrue(largest.showsNotice("Skipped", timeout: 30), "the notice")
    // No row says `Skipped`: the notice's words are the only such text. Read once the three are laid out one under the
    // other, each starting where the words start; the frames of the last read are what a failure names.
    var frames: (words: CGRect, moveTo: CGRect, undo: CGRect) = (.null, .null, .null)
    let stacked = waitUntil(timeout: 10) {
      let words = largest.staticTexts.matching(NSPredicate(format: "label == %@", "Skipped")).allElementsBoundByIndex
        .map(\.frame).filter { $0.height > 0 }.min { $0.minY < $1.minY } ?? .null
      frames = (words, largest.buttons[Self.moveTo].frame, largest.buttons["Undo"].frame)
      return !words.isNull && frames.moveTo.minY >= words.maxY - 1 && frames.undo.minY >= frames.moveTo.maxY - 1
        && abs(frames.moveTo.minX - words.minX) <= 1 && abs(frames.undo.minX - words.minX) <= 1
    }
    keepScreenshot("Skipped with Move to, largest text", of: largest)
    XCTAssertTrue(stacked, "the words, Move to and Undo one under the other at one edge: \(frames)")
    let window = largest.windows.firstMatch.frame
    XCTAssertTrue(window.contains(frames.moveTo) && window.contains(frames.undo), "nothing cut by the screen: \(frames)")
    largest.terminate()
  }

  // MARK: Helpers

  private static let anotherDay = "Another day"
  private static let moveTo = "Move to"
  private static let pickDate = "Pick date…"

  /// With a menu of days just opened inside a notice's time: waits only for its title and its first item (two queries
  /// a pass, no walk of every button), then chooses its first day, or on a day whose menu holds `Pick date…` alone (a
  /// Sunday) tomorrow in the calendar `Pick date…` opens. Returns the day chosen, counted from today.
  @MainActor
  private func chooseTheFirstDay(
    _ today: Date, inTheMenuTitled title: String, in app: XCUIApplication, file: StaticString = #filePath,
    line: UInt = #line
  ) throws -> Int {
    let first = Self.menuItems(today)[0]
    guard waitUntil(timeout: 10, { app.staticTexts[title].exists && app.buttons[first].exists }) else {
      failKeepingTheScreen("no menu titled \(title) holding \(first)", of: app, file: file, line: line)
      throw XCTestError(.failureWhileWaiting)
    }
    app.buttons[first].tap()
    guard let day = Words.moveDays(today).first else {
      try calendarDay(today, adding: 1, in: app).tap()
      return 1
    }
    return day
  }

  /// A menu of days' items as the menu shows them: the days' short labels, then `Pick date…`.
  private static func menuItems(_ today: Date) -> [String] {
    Words.moveDays(today).map { Words.shortLabel(today, adding: $0) } + [pickDate]
  }

  /// Waits up to 10 seconds for a menu titled `title` holding `items`, top to bottom in that order, and no other day
  /// (a button labelled like `Sat 12/5`): each pass is one snapshot of the app, not a query per button. Used only where
  /// no notice's time runs.
  @MainActor
  private func menuShows(_ title: String, _ items: [String], in app: XCUIApplication) -> Bool {
    let aDay = try? NSRegularExpression(pattern: "^(Sun|Mon|Tue|Wed|Thu|Fri|Sat) [0-9]{1,2}/[0-9]{1,2}$")
    return waitUntil(timeout: 10) {
      guard let root = try? app.snapshot() else { return false }
      var titled = false
      var shown: [(label: String, top: CGFloat)] = []
      func walk(_ element: XCUIElementSnapshot) {
        let label = element.label
        if element.elementType == .staticText, label == title { titled = true }
        let isADay = aDay?.firstMatch(in: label, range: NSRange(label.startIndex..., in: label)) != nil
        if element.elementType == .button, element.frame.height > 0, items.contains(label) || isADay {
          shown.append((label, element.frame.minY))
        }
        element.children.forEach(walk)
      }
      walk(root)
      return titled && shown.sorted { $0.top < $1.top }.map(\.label) == items
    }
  }

  /// Waits up to `timeout` seconds for `condition`, read on each pass of a predicate expectation.
  @MainActor
  private func waitUntil(timeout: TimeInterval, _ condition: @escaping () -> Bool) -> Bool {
    let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
    return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
  }

  /// Drags the page until `element` is wholly in the part of the list a person sees uncovered: below the list's top and
  /// above the translucent tab bar, which the list runs under. Each drag is no longer than what is needed (at most
  /// 300 points) and starts and ends in that area. Then waits for its frame to hold there.
  @MainActor
  private func bringWhole(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
    let list = app.collectionViews.firstMatch
    func uncovered() -> CGRect {
      let tabs = app.tabBars.firstMatch
      let bottom = tabs.exists ? tabs.frame.minY : list.frame.maxY
      return CGRect(x: list.frame.minX, y: list.frame.minY, width: list.frame.width, height: bottom - list.frame.minY)
    }
    for _ in 0..<8 {
      if waitUntil(timeout: 2, { element.exists && uncovered().contains(element.frame) }) { break }
      let area = uncovered()
      let over = element.exists ? element.frame.maxY - area.maxY + 16 : 300
      let below = element.exists ? area.minY + 16 - element.frame.minY : 0
      let distance = over > 0 ? -min(over, 300) : min(max(below, 0), 300)
      let start = list.coordinate(withNormalizedOffset: .zero)
        .withOffset(CGVector(dx: area.midX - list.frame.minX, dy: area.midY - list.frame.minY))
      start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)))
    }
    return waitUntil(timeout: 5) { element.exists && uncovered().contains(element.frame) }
  }

  /// Whether a notice of a move or a failure appears within `seconds`: words outside the page's rows starting `Moved`,
  /// `Not moved` or `Not done`.
  @MainActor
  private func anyNoticeAppears(in app: XCUIApplication, within seconds: TimeInterval) -> Bool {
    let words = NSPredicate(
      format: "label BEGINSWITH 'Moved' OR label BEGINSWITH 'Not moved' OR label BEGINSWITH 'Not done'")
    return waitUntil(timeout: seconds) {
      app.staticTexts.matching(words).count > app.collectionViews.firstMatch.staticTexts.matching(words).count
    }
  }

  /// Swipes the open calendar's sheet down from its month's row, as a person closes it, and waits for it to go.
  @MainActor
  private func swipeTheCalendarDown(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) throws {
    let next = app.buttons["Next Month"]
    XCTAssertTrue(next.waitForExistence(timeout: 10), "the calendar", file: file, line: line)
    let window = app.windows.firstMatch.frame
    let top = app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
    let start = top.withOffset(CGVector(dx: window.midX, dy: next.frame.midY))
    start.press(forDuration: 0.1, thenDragTo: top.withOffset(CGVector(dx: window.midX, dy: window.maxY - 10)))
    XCTAssertTrue(
      waitUntil(timeout: 10) { !next.exists }, "the calendar's sheet goes when swiped down", file: file, line: line)
  }

  /// The day `days` after `today` in the open calendar, the month turned forward to it when needed.
  @MainActor
  private func calendarDay(_ today: Date, adding days: Int, in app: XCUIApplication) throws -> XCUIElement {
    // The calendar's own label for a day: "Tuesday, December 1" (with "Today, " before the system's today). A day in
    // another year than the system's may carry its year ("Friday, January 1, 2027"): taken too, but that form is
    // unverified (no run has been made on Dec 31).
    let monthDay = ", \(Words.calendarLabel(today, adding: days))"
    let withYear = "\(monthDay), \(Words.iso(today, adding: days).prefix(4))"
    let day = app.buttons.matching(
      NSPredicate(format: "label ENDSWITH %@ OR label ENDSWITH %@", monthDay, withYear)
    ).firstMatch
    let next = app.buttons["Next Month"]
    XCTAssertTrue(next.waitForExistence(timeout: 10), "the calendar")
    for _ in 0..<2 where !day.waitForExistence(timeout: 2) {
      next.tap()
    }
    XCTAssertTrue(day.exists, "the day in the calendar")
    return day
  }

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

  /// Any suggestion's cell.
  @MainActor
  private func anySuggestion(in app: XCUIApplication) -> XCUIElement {
    app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Suggestion, ")).firstMatch
  }

  /// The fold `1 more open`: a cell of the list with the button trait (which UI automation still lists as a cell; the
  /// editor's `GuestTapTests` hold the trait and the expanded status).
  @MainActor
  private func fold(in app: XCUIApplication) -> XCUIElement {
    app.cells.matching(NSPredicate(format: "label == %@", Self.moreOpen)).firstMatch
  }

  /// A row under `N more open`, which VoiceOver reads as `<title>, <age>`.
  @MainActor
  private func openRow(_ label: String, in app: XCUIApplication) -> XCUIElement {
    app.cells.matching(NSPredicate(format: "label == %@", label)).firstMatch
  }

  /// The five suggestions skipped on the server before the launch (only `1 more open` is drawn), the caret in the line
  /// under `Events`, and a key every half second; meanwhile the server reopens the five, which the app learns of when
  /// it loads the workspace after a save of his words (the save's answer does not start from its copy). Returns once the line says `Suggestions
  /// ready`, with `Show`, and no suggestion is drawn: the app and the line he types in, keys still coming until then.
  @MainActor
  private func typeUntilTheSuggestionsAreHeld(on server: SeededServer) async throws -> Typing {
    let today = try Wrapper.today()
    try await server.send(["type": "skip-draft", "pageId": Self.todayPage(today), "itemIds": Self.allItems])
    let app = XCUIApplication.daythread(server: server.base, store: Wrapper.storeName())
    app.launch()
    XCTAssertTrue(app.buttons[dayHeader(today)].waitForExistence(timeout: 30), "today's title")
    XCTAssertTrue(fold(in: app).waitForExistence(timeout: 30), "the fold, with nothing else open")
    XCTAssertFalse(anySuggestion(in: app).exists, "no suggestion")
    XCTAssertFalse(app.buttons["Apply all"].exists, "no line")

    // The line under `Events`, near the top: the line above the page stays on the screen while he types there (at the
    // end of the page the list scrolls it away). The test takes what it typed out again (`takeOutWhatHeTyped`).
    let events = app.line("Events")
    XCTAssertTrue(events.exists, "the Events heading")
    let line = try XCTUnwrap(
      app.lines.first { $0.frame.minY >= events.frame.maxY && $0.isHittable }, "the line under Events")
    line.tapAtTheEnd()
    let typed = app.focusedLine
    XCTAssertTrue(typed.waitForExistence(timeout: 10), "the caret in the line under Events")
    let words = typed.value as? String ?? ""
    app.useKeyboard(.english)
    let letters = Array("held while i type ")
    let ready = app.staticTexts["Suggestions ready"]
    let deadline = Date().addingTimeInterval(20)
    var keys = 0
    while !ready.exists {
      guard Date() < deadline else {
        failKeepingTheScreen("no Suggestions ready within 20 seconds of typing", of: app)
        throw XCTestError(.failureWhileWaiting)
      }
      typed.typeText(String(letters[keys % letters.count]))
      keys += 1
      if keys == 2 { try await server.reopenTodaysDraft(today: today) }
      try await Task.sleep(nanoseconds: 500_000_000)
    }
    XCTAssertTrue(app.buttons["Show"].exists, "with Show")
    XCTAssertFalse(anySuggestion(in: app).exists, "no suggestion is drawn while they are held")
    XCTAssertFalse(app.buttons["Apply all"].exists, "the held line has no Apply all")
    XCTAssertTrue(fold(in: app).exists, "the fold drawn before they came stays")
    return Typing(app: app, line: typed, words: words, pageId: Self.todayPage(today))
  }

  /// The app a hold test types in, the line it types in, that line's words before it typed, and today's page.
  private struct Typing {
    let app: XCUIApplication
    let line: XCUIElement
    let words: String
    let pageId: String
  }

  /// Takes the characters the test typed out of its line again, with the keyboard's Delete key, and waits until the
  /// server holds the line with its words as they were, so the next test's launch loads the page as seeded. A test that
  /// fails before this leaves what it typed on the page (the line under `Events`, which no other test reads).
  @MainActor
  private func takeOutWhatHeTyped(_ typing: Typing, on server: SeededServer) async throws {
    let typed = (typing.line.value as? String ?? "").count - typing.words.count
    XCTAssertGreaterThan(typed, 0, "the test typed in its line")
    typing.line.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: max(typed, 0)))
    XCTAssertEqual(typing.line.value as? String ?? "", typing.words, "its line as it was")
    let words = typing.words
    try await server.waitForLines(of: typing.pageId, timeout: 10, "the line under Events back to \"\(words)\"") { lines in
      guard let heading = lines.firstIndex(where: { $0.type == "heading" && $0.words == "Events" }),
        lines.indices.contains(heading + 1)
      else { return false }
      return lines[heading + 1].words == words
    }
  }

  /// When the test ends, has the server undo `plus`'s plan of `Fix the bike` if it is still planned for today: the
  /// workspace's last undoable operation, which the add is when the test left it so.
  private func undoTheAddWhenDone(on server: SeededServer) {
    // Blocks run last-added first: the app is ended (on the main actor), then the server is asked (off it).
    addTeardownBlock {
      let today = Words.iso(try Wrapper.today())
      guard try await server.plannedDay(of: Self.fixTheBike) == today else { return }
      let workspace = try await server.workspace().workspace
      let undo = try XCTUnwrap(
        (workspace["undo"] as? [String: Any])?["operationId"] as? String, "the workspace names no operation to undo")
      try await server.send(["type": "undo", "targetOperationId": undo])
      try await server.waitForPlannedDay(of: Self.fixTheBike, nil, timeout: 10)
    }
    endTheAppFirstWhenDone()
  }

  /// The app ended before a teardown block added earlier asks the server, so nothing it still has out lands after.
  /// The ending is a synchronous block of its own, and the server's blocks are not isolated to the main actor: an
  /// async teardown block on the main actor never runs after a failure that stopped the test (a failed tap, an
  /// `XCTUnwrap`), and the run then hangs in `Tear Down`.
  private func endTheAppFirstWhenDone() {
    addTeardownBlock { XCUIApplication().terminate() }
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
    let testName = name
    addTeardownBlock {
      if throughTheSlowProxy {
        do {
          try await SeededServer(base: try Wrapper.value("DAYTHREAD_SLOW_DRAFT_SERVER_URL")).waitUntilIdle()
        } catch {
          XCTFail("the slow proxy did not say it was idle: \(error)")
        }
      }
      let today = try Wrapper.today()
      let notUndone = try await server.reopenTodaysDraft(today: today)
      guard notUndone.isEmpty else {
        // Said once, here; the later tests of the class are stopped in `setUpWithError`, naming this one.
        let said = "\(testName) left a move the server could not undo (\(notUndone.joined(separator: "; ")))"
        Self.seedChangedBy.withLock { if $0 == nil { $0 = said } }
        XCTFail("\(said); the seed is changed for the rest of this run")
        return
      }
      try await server.waitForDraftItems(["i1", "i2", "i3", "i4", "i5"], "open", on: Self.todayPage(today))
    }
    endTheAppFirstWhenDone()
  }

  /// A failure that keeps the screen and the accessibility tree first, for a step the rest of the test needs (with
  /// `continueAfterFailure` false the failure ends the test; the caller returns after it all the same).
  @MainActor
  private func failKeepingTheScreen(
    _ message: String, of app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
  ) {
    keepScreenshot("failed: \(message)", of: app)
    let tree = XCTAttachment(string: app.debugDescription)
    tree.name = "the accessibility tree when it failed"
    tree.lifetime = .keepAlways
    add(tree)
    print("DraftUITests: the accessibility tree when it failed:\n\(app.debugDescription)")
    XCTFail(message, file: file, line: line)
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

  /// The day the draft's item `id` is moved to on the server now (`until`), nil when it is not moved: one read.
  fileprivate func until(of id: String, on pageId: String) async throws -> String? {
    try await draftItems(on: pageId).first { $0["id"] as? String == id }?["until"] as? String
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

  /// Puts today's draft back as seeded: first a move left in it (`Another day`'s `move-draft`, `Move to`'s
  /// `snooze-draft`: an item with `until`) undone by the server's `undo` of the operation that moved it, the only
  /// command that clears an `until` (`reopen-draft` passes over such an item and, with nothing reopened, refuses); then
  /// an apply undone the same way (each item names its operation, `by`), and a skip reopened as the notice's Undo does
  /// (`reopen-draft`, with the day each skipped to-do is planned on). Returns the moves it could not undo, each said in
  /// words; an item still moved is left out of the reopen, which would refuse it.
  @discardableResult
  fileprivate func reopenTodaysDraft(today: Date) async throws -> [String] {
    let pageId = "day:\(Words.iso(today))"
    let notUndone = try await undoTheMoves(on: pageId, today: today)
    let items = try await draftItems(on: pageId).filter { !($0["until"] is String) }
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
    return notUndone
  }

  /// Undoes each move left in the draft while the workspace's one undo slot still holds it, and waits until each of its
  /// to-dos is planned where the seed plans it again (eight days ago). One `snooze-draft` moves several items under one
  /// operation, which one `undo` takes back together: the moves are grouped by their operation (`by`) and each undone
  /// once. A move the slot no longer holds cannot be undone by any command: it is returned, said in words, and its items
  /// stay moved for the rest of this run (a fresh `ui-test.sh` reseeds).
  private func undoTheMoves(on pageId: String, today: Date) async throws -> [String] {
    let moved = try await draftItems(on: pageId).filter { $0["until"] is String }
    let moves = Dictionary(grouping: moved) { $0["by"] as? String ?? "(none)" }
    guard !moves.isEmpty else { return [] }
    let now = try await workspace().workspace
    let tasks = try XCTUnwrap(now["tasks"] as? [[String: Any]])
    var notUndone: [String] = []
    for (by, group) in moves.sorted(by: { $0.key < $1.key }) {
      let ids = group.compactMap { $0["id"] as? String }.sorted()
      let slot = (try await workspace().workspace["undo"] as? [String: Any])?["operationId"] as? String
      guard slot == by else {
        notUndone.append("the move \(by) of \(ids) could not be undone: the undo slot holds \(slot ?? "nothing")")
        continue
      }
      try await send(["type": "undo", "targetOperationId": by])
      for item in group {
        let title = tasks.first { $0["id"] as? String == item["taskId"] as? String }?["title"] as? String ?? ""
        try await waitForPlannedDay(of: title, Words.iso(today, adding: -8))
      }
    }
    return notUndone
  }
}
