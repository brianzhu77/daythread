import Synchronization
import XCTest

/// The Tasks tab (`native-phase-1.md` §15, slice 1e.1) by real touches, on its own seeded server (`native/scripts/
/// ui-test.sh`, port 3747): the four lists, a tick and its second's hold, each action of a row's `⋯`, its swipe, its
/// `More` and its context menu with the notice's `Undo`, the swipe closed by another row's action, the tab tapped again,
/// and the screen as it looks. Each test that changes a to-do has one of its own, ends with its `Undo` where it has one,
/// and has the server put the to-do back when it ends (its planned day, `paused` or status, by the server's own
/// commands, waited for), so every test meets the seed as it was. Today is the server's, read from the wrapper.
final class TasksUITests: XCTestCase {
  /// The first test whose restore could not put its to-do back, and why: every later test of the class would meet a
  /// seed that is not the seed, so each stops in `setUp`, naming it. Set once. Also written to the seeded server
  /// (`SeededServer.markSeedChanged`): the test runner is restarted after a failure in an async test, which forgets this.
  private static let seedChangedBy = Mutex<String?>(nil)

  override func setUp() async throws {
    continueAfterFailure = false
    if let first = Self.seedChangedBy.withLock({ $0 }) { throw SeedChanged(first: first) }
    if let first = try await tasksServer().seedChangedMark(page: "tasks-seed-changed") {
      throw SeedChanged(first: first)
    }
  }

  override func tearDown() {
    XCUIDevice.shared.orientation = .portrait
  }

  // MARK: What shows

  @MainActor
  func test_the_four_lists_show() throws {
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try openTasks()
    XCTAssertTrue(app.navigationBars["Tasks"].exists, "the large title")
    for segment in ["Today", "Upcoming", "Open", "Not today"] {
      XCTAssertTrue(app.collectionViews.buttons[segment].exists, "the segment \(segment)")
    }

    XCTAssertTrue(words("Pack the bag", in: app).exists)
    XCTAssertTrue(words("Buy sunscreen", in: app).exists, "the sub-task")
    let parent = app.buttons["Mark Pack the bag done"]
    let child = app.buttons["Mark Buy sunscreen done"]
    let stepped = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in
        parent.exists && child.exists && child.frame.minX >= parent.frame.minX + 40
      }, object: nil)
    XCTAssertEqual(
      waited(stepped, 10), .completed,
      "the sub-task's circle a step in: \(child.frame.minX) against \(parent.frame.minX)")
    XCTAssertTrue(words("Call the bank, Due today", in: app).exists, "due today, its tag")

    app.collectionViews.buttons["Upcoming"].tap()
    let start = header(Words.longLabel(today, adding: 3), in: app)
    let due = header(Words.longLabel(today, adding: 5), in: app)
    let starting = words("Renew the passport, Start", in: app)
    let dueRow = words("Renew the passport, Due", in: app)
    let ordered = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in
        start.exists && due.exists && starting.exists && dueRow.exists
          && start.frame.maxY <= starting.frame.minY + 1 && starting.frame.maxY <= due.frame.minY + 1
          && due.frame.maxY <= dueRow.frame.minY + 1
      }, object: nil)
    XCTAssertEqual(
      waited(ordered, 10), .completed,
      "each row under its day: \(start.frame), \(starting.frame), \(due.frame), \(dueRow.frame)")
    XCTAssertTrue(header(Words.longLabel(today, adding: 2), in: app).exists)
    XCTAssertTrue(words("Pay the rent, Do · Due · Start", in: app).exists, "one row, its three facts")

    app.collectionViews.buttons["Open"].tap()
    XCTAssertTrue(
      words("under Clean the garage, Sort the boxes", prefix: true, in: app).waitForExistence(timeout: 10),
      "a sub-task of a done to-do, with its parent's line")
    XCTAssertTrue(app.staticTexts["\u{21B3} Clean the garage"].exists, "the parent line drawn")
    XCTAssertTrue(words("Fix the bike, Unscheduled", in: app).exists)

    app.collectionViews.buttons["Not today"].tap()
    XCTAssertTrue(words("Water the ferns", prefix: true, in: app).waitForExistence(timeout: 10), "set aside")
    app.terminate()
  }

  // MARK: A tick

  /// A tick holds every row of its to-do, drawn done, for a second, then they go (the hold's length, every row and the
  /// second tap inside it are the hosted tests', Task 9). No wait or scroll comes between the tap and the read.
  @MainActor
  func test_a_tick_holds_both_rows_of_renew_the_passport_and_then_they_go() async throws {
    let server = try tasksServer()
    let title = "Renew the passport"
    reopenWhenDone(title, on: server)
    let app = try openTasks()
    app.collectionViews.buttons["Upcoming"].tap()
    let circles = app.buttons.matching(identifier: "Mark \(title) done")
    let both = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 2"), object: circles)
    XCTAssertEqual(waited(both, 10), .completed, "a row under each of its two days")
    // The row under the day it starts, by its words, not by its place among the circles.
    let tappedRow = app.collectionViews.cells.containing(
      NSPredicate(format: "label == %@", "\(title), Start")
    ).buttons["Mark \(title) done"]

    let tapBegan = Date()
    tappedRow.tap()
    let tapReturned = Date().timeIntervalSince(tapBegan)
    // One read of the row tapped, its existence and its value together (one snapshot), made at once: an
    // `XCTNSPredicateExpectation` bounded under a second never evaluated here (it polls about once a second).
    let snapshot = try? tappedRow.snapshot()
    let readEnded = Date().timeIntervalSince(tapBegan)
    let timings = "the tap returned after \(tapReturned) s, the read ended \(readEnded) s after the tap began"
    // UI automation's tap waits for the app to be idle: on a loaded machine the read can come after the second's
    // hold has ended, which says nothing of the app (as `TypingFeelTests`' held-alone test, which skips when the
    // machine itself stalled). Then the drawn-done read is not asserted; the rest is, and the test is reported skipped.
    var tooSlow: String?
    if readEnded > 0.95 {
      tooSlow = "the machine was too slow to observe the second's hold: \(timings)"
      let note = XCTAttachment(string: tooSlow ?? "")
      note.name = "hold not observed"
      note.lifetime = .keepAlways
      add(note)
    } else {
      XCTAssertEqual(snapshot?.value as? String, "done", "the row tapped stays, drawn done (\(timings))")
    }
    let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 0"), object: circles)
    XCTAssertEqual(waited(gone, 5), .completed, "then both rows go")
    try await server.waitForStatus(of: title, "done", timeout: 10)
    app.terminate()
    if let tooSlow { throw XCTSkip(tooSlow) }
  }

  // MARK: The actions

  @MainActor
  func test_plan_today_from_open_then_undo() async throws {
    let server = try tasksServer()
    let title = "Plan me today"
    undoTheLastWhenDone(title, plannedOn: nil, on: server)
    let app = try openTasks()
    app.collectionViews.buttons["Open"].tap()
    try choose("Plan today", fromTheMenuOf: title, in: app)

    XCTAssertTrue(app.showsNotice("On today", timeout: 30), "the notice")
    // The row stays in `Open`, changed in place with the answer: its tag `Unscheduled` gone. A short bounded wait:
    // `Undo` must be tapped while the notice shows.
    XCTAssertTrue(words(title, in: app).waitForExistence(timeout: 2), "the row redrawn in place, with no tag")
    tapUndo(in: app)
    // Scrolled away while the Undo's answer comes, then back: the row it changed shows the answer, not the cell's
    // old content.
    let list = app.collectionViews.firstMatch
    list.swipeUp()
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30))
    try await server.waitForPlannedDay(of: title, nil, timeout: 30)
    list.swipeDown()
    list.swipeDown()
    XCTAssertTrue(words("\(title), Unscheduled", in: app).waitForExistence(timeout: 10), "its tag back")
    XCTAssertFalse(words(title, in: app).exists, "no row of it left without its tag")
    app.terminate()
  }

  /// Through the swipe's own action, found inside the row's cell level with its `More` (the control's `Not today`
  /// segment has the same name): the action runs, no swipe is left open, the app answers (Task 7's test host's pin).
  @MainActor
  func test_not_today_from_today_then_undo() async throws {
    let server = try tasksServer()
    let today = try Wrapper.today()
    let title = "Set me aside"
    planWhenDone(title, on: Words.iso(today), server: server)
    let app = try openTasks()
    openSwipe(of: words(title, in: app), in: app)
    try swipeAction("Not today", in: app).tap()

    XCTAssertTrue(app.showsNotice("Not today \u{2014} won\u{2019}t carry over", timeout: 30), "the notice")
    // The row leaves with the state that holds the answer, the one the notice came with. A short bounded wait:
    // `Undo` must be tapped while the notice shows.
    XCTAssertTrue(words(title, in: app).waitForNonExistence(timeout: 2), "it leaves Today")
    tapUndo(in: app)
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30))
    XCTAssertFalse(swipeMore(in: app).exists, "no swipe left open")
    XCTAssertEqual(app.state, .runningForeground, "the app is alive")
    XCTAssertTrue(words(title, in: app).waitForExistence(timeout: 30), "back in Today")
    try await server.waitForPlannedDay(of: title, Words.iso(today), timeout: 30)
    let paused = try await server.paused(title)
    XCTAssertFalse(paused)
    app.terminate()
  }

  @MainActor
  func test_bring_back_to_today_then_undo() async throws {
    let server = try tasksServer()
    let title = "Bring me back"
    putAsideWhenDone(title, on: server)
    let app = try openTasks()
    app.collectionViews.buttons["Not today"].tap()
    try choose("Bring back to today", fromTheMenuOf: title, in: app)

    XCTAssertTrue(app.showsNotice("On today", timeout: 30), "the notice")
    tapUndo(in: app)
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30))
    try await server.waitForPaused(title, timeout: 30)
    app.terminate()
  }

  /// `More` taken from the swipe, its sheet's first day after tomorrow chosen: the sheet has gone before the item runs,
  /// so it is sent and said (Task 10's `More` order, seen on the simulator).
  @MainActor
  func test_another_day_by_the_swipe_and_more_then_undo() async throws {
    let server = try tasksServer()
    let today = try Wrapper.today()
    let title = "Move me"
    undoTheLastWhenDone(title, plannedOn: nil, on: server)
    let app = try openTasks()
    app.collectionViews.buttons["Open"].tap()
    let row = words("\(title), Unscheduled", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    openSwipe(of: row, in: app)
    swipeMore(in: app).tap()
    let (label, days) = Self.dayAfterTomorrow(today)
    let item = app.buttons["\(label) · \(Words.shortLabel(today, adding: days))"]
    XCTAssertTrue(item.waitForExistence(timeout: 10), "More's sheet")
    XCTAssertTrue(app.buttons["Pick date…"].exists)
    item.tap()

    XCTAssertTrue(app.showsNotice("Moved to \(Words.shortLabel(today, adding: days))", timeout: 30), "the notice")
    tapUndo(in: app)
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30))
    try await server.waitForPlannedDay(of: title, nil, timeout: 30)
    app.terminate()
  }

  @MainActor
  func test_pick_date_then_undo() async throws {
    let server = try tasksServer()
    let today = try Wrapper.today()
    let title = "Pick a day for me"
    undoTheLastWhenDone(title, plannedOn: nil, on: server)
    let app = try openTasks()
    app.collectionViews.buttons["Open"].tap()
    try choose("Pick date…", fromTheMenuOf: title, in: app)
    try calendarDay(today, adding: 1, in: app).tap()

    XCTAssertTrue(app.showsNotice("Moved to \(Words.shortLabel(today, adding: 1))", timeout: 30), "the notice")
    tapUndo(in: app)
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30))
    try await server.waitForPlannedDay(of: title, nil, timeout: 30)
    app.terminate()
  }

  /// A press on the words: the list's context menu, the menu's groups; dismissed, nothing is sent.
  @MainActor
  func test_the_context_menu_holds_the_menus_groups() async throws {
    let server = try tasksServer()
    let today = try Wrapper.today()
    endTheAppFirstWhenDone()
    let app = try openTasks()
    app.collectionViews.buttons["Open"].tap()
    let row = words("Fix the bike, Unscheduled", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    // The to-do's own state, not the workspace's revision: the app may write by itself meanwhile.
    let before = try await server.state(of: "Fix the bike")
    row.press(forDuration: 1.2)
    XCTAssertTrue(app.buttons["Plan today"].waitForExistence(timeout: 10), "the first group")
    try showAnotherDay(in: app)
    for (label, days) in Self.allDays(today) {
      XCTAssertTrue(app.buttons["\(label) · \(Words.shortLabel(today, adding: days))"].exists, "\(label)")
    }
    XCTAssertTrue(app.buttons["Pick date…"].exists)
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
    XCTAssertTrue(app.buttons["Plan today"].waitForNonExistence(timeout: 10), "dismissed")
    let after = try await server.state(of: "Fix the bike")
    XCTAssertEqual(after, before, "nothing sent for it")
    app.terminate()
  }

  /// D25: a to-do planned today and moved to another day from Tasks stays in `Today` (the web's behaviour). Chosen from
  /// its `⋯` while another row's swipe is open, which that choice closes (Task 7's test host's pin).
  @MainActor
  func test_another_day_from_today_keeps_the_row_in_today() async throws {
    let server = try tasksServer()
    let today = try Wrapper.today()
    let title = "Move me from today"
    planWhenDone(title, on: Words.iso(today), server: server)
    let app = try openTasks()
    openSwipe(of: words("Call the bank, Due today", in: app), in: app)
    let (label, days) = Self.lastAnotherDay(today)
    try choose("\(label) · \(Words.shortLabel(today, adding: days))", fromTheMenuOf: title, in: app)

    XCTAssertTrue(app.showsNotice("Moved to \(Words.shortLabel(today, adding: days))", timeout: 30), "the notice")
    XCTAssertTrue(words(title, in: app).exists, "still in Today")
    XCTAssertFalse(swipeMore(in: app).exists, "the other row's swipe closed")
    tapUndo(in: app)
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30))
    try await server.waitForPlannedDay(of: title, Words.iso(today), timeout: 30)
    app.terminate()
  }

  // MARK: The swipe and VoiceOver (Task 7's test host's pins, on the real screen)

  /// With `Call the bank`'s swipe open, a tap on `Pack the bag`'s circle ticks it and closes the swipe.
  @MainActor
  func test_a_tap_on_another_rows_circle_closes_the_open_swipe_and_ticks() async throws {
    let server = try tasksServer()
    let title = "Pack the bag"
    reopenWhenDone(title, on: server)
    let app = try openTasks()
    openSwipe(of: words("Call the bank, Due today", in: app), in: app)
    app.buttons["Mark \(title) done"].tap()
    XCTAssertTrue(swipeMore(in: app).waitForNonExistence(timeout: 5), "the swipe is closed")
    try await server.waitForStatus(of: title, "done", timeout: 10)
    app.terminate()
  }

  // MARK: The tab

  /// The Tasks tab tapped again (§15.7, D2): from a scrolled `Open` with the large title collapsed, the list goes to
  /// its very top with the title expanded, still `Open`; a tap at that top shows `Today`. Read only.
  @MainActor
  func test_the_tab_tapped_again_goes_to_the_top_then_today() throws {
    endTheAppFirstWhenDone()
    let app = try openTasks()
    let tasksTab = app.tabBars.buttons["Tasks"]
    XCTAssertTrue(waitForBar(app) { $0 > 90 }, "the large title shows at first")
    let expanded = app.navigationBars.firstMatch.frame.height
    app.collectionViews.buttons["Open"].tap()
    let list = app.collectionViews.firstMatch
    list.swipeUp()
    list.swipeUp()
    XCTAssertTrue(waitForBar(app) { $0 < expanded - 20 }, "scrolled, the title collapses into the bar")

    tasksTab.tap()
    XCTAssertTrue(waitForBar(app) { abs($0 - expanded) < 1 }, "at the very top, the title expanded again")
    XCTAssertTrue(words("Fix the bike, Unscheduled", in: app).exists, "still Open")

    tasksTab.tap()
    // `Open` lists today's to-dos too: the segment says which list is shown.
    let today = app.collectionViews.buttons["Today"]
    let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: today)
    XCTAssertEqual(waited(shown, 10), .completed, "at the top, Today")
    XCTAssertFalse(words("Fix the bike, Unscheduled", in: app).exists, "Open's rows gone")
    app.terminate()
  }

  // MARK: How it looks

  /// The evidence of `tests/evidence/native-phase-1e1/`, of the device's screen: light, the four lists, `⋯`'s menu, the
  /// swipe, `More`'s sheet, the context menu and a notice with `Undo`; dark, `Today` and `Upcoming`; the largest text
  /// size (the app's launch argument), light, the list button and a row with its tag under its words; landscape, or a
  /// note that the simulator did not turn the app. The appearance and the orientation are put back in a synchronous
  /// teardown block of their own.
  @MainActor
  func test_tasks_as_it_looks() async throws {
    let server = try tasksServer()
    undoTheLastWhenDone("Plan me today", plannedOn: nil, on: server)
    let appearance = XCUIDevice.shared.appearance
    addTeardownBlock {
      XCUIDevice.shared.appearance = appearance
      XCUIDevice.shared.orientation = .portrait
    }
    XCUIDevice.shared.appearance = .light
    let app = try openTasks()
    keepScreenshot("today")
    // Pulled to refresh, then another list chosen: the list at its top, nothing blank above the control.
    let list = app.collectionViews.firstMatch
    let top = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
    top.press(forDuration: 0.05, thenDragTo: top.withOffset(CGVector(dx: 0, dy: 300)))
    app.collectionViews.buttons["Upcoming"].tap()
    XCTAssertTrue(words("Pay the rent, Do · Due · Start", in: app).waitForExistence(timeout: 10))
    // `upcoming-light.png` is this screen, taken after the pull.
    keepScreenshot("upcoming")
    let control = app.collectionViews.segmentedControls.firstMatch
    let seated = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in
        control.exists && abs(control.frame.minY - app.navigationBars.firstMatch.frame.maxY - 8) < 2
      }, object: nil)
    XCTAssertEqual(
      waited(seated, 10), .completed,
      "the control right under the bar: \(control.frame), the bar \(app.navigationBars.firstMatch.frame)")
    app.collectionViews.buttons["Not today"].tap()
    XCTAssertTrue(words("Bring me back", prefix: true, in: app).waitForExistence(timeout: 10))
    keepScreenshot("not today")
    app.collectionViews.buttons["Open"].tap()
    let bike = words("Fix the bike, Unscheduled", in: app)
    XCTAssertTrue(bike.waitForExistence(timeout: 10))
    keepScreenshot("open")

    app.buttons["Actions for Fix the bike"].tap()
    XCTAssertTrue(app.buttons["Plan today"].waitForExistence(timeout: 10), "⋯'s menu")
    keepScreenshot("menu open")
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
    XCTAssertTrue(app.buttons["Plan today"].waitForNonExistence(timeout: 10))

    openSwipe(of: bike, in: app)
    keepScreenshot("swipe")
    swipeMore(in: app).tap()
    XCTAssertTrue(app.buttons["Pick date…"].waitForExistence(timeout: 10), "More's sheet")
    keepScreenshot("more")
    // iOS 26 draws a phone's action sheet with no `Cancel` button: a tap outside it cancels.
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
    XCTAssertTrue(app.buttons["Pick date…"].waitForNonExistence(timeout: 10))

    bike.press(forDuration: 1.2)
    XCTAssertTrue(app.buttons["Plan today"].waitForExistence(timeout: 10), "the context menu")
    keepScreenshot("context menu")
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
    XCTAssertTrue(app.buttons["Plan today"].waitForNonExistence(timeout: 10))

    try choose("Plan today", fromTheMenuOf: "Plan me today", in: app)
    XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 30), "the notice")
    keepScreenshot("notice with undo")
    app.buttons["Undo"].tap()
    XCTAssertTrue(app.showsNotice("Undone", timeout: 30))
    try await server.waitForPlannedDay(of: "Plan me today", nil, timeout: 30)
    app.terminate()

    XCUIDevice.shared.appearance = .dark
    let dark = try openTasks()
    keepScreenshot("today, dark")
    dark.collectionViews.buttons["Upcoming"].tap()
    XCTAssertTrue(words("Pay the rent, Do · Due · Start", in: dark).waitForExistence(timeout: 10))
    keepScreenshot("upcoming, dark")
    dark.terminate()
    XCUIDevice.shared.appearance = .light

    let largest = try openTasks(arguments: [
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ])
    let listButton = largest.collectionViews.buttons["Today"]
    XCTAssertTrue(listButton.exists, "the list button")
    let bank = words("Call the bank, Due today", in: largest)
    XCTAssertTrue(bank.exists)
    let bankWords = bank.staticTexts["Call the bank"]
    let tag = largest.collectionViews.staticTexts["Due today"]
    let under = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in
        bankWords.exists && tag.exists && tag.frame.minY >= bankWords.frame.maxY - 1
          && abs(tag.frame.minX - bankWords.frame.minX) < 1
      }, object: nil)
    XCTAssertEqual(
      waited(under, 10), .completed,
      "the tag under the words, at their start: \(tag.frame), \(bankWords.frame)")
    keepScreenshot("today, largest text")
    listButton.tap()
    XCTAssertTrue(largest.buttons["Upcoming"].waitForExistence(timeout: 10), "the list button's menu")
    keepScreenshot("list button menu, largest text")
    largest.buttons["Upcoming"].tap()
    XCTAssertTrue(largest.collectionViews.buttons["Upcoming"].waitForExistence(timeout: 10))
    keepScreenshot("upcoming, largest text")
    largest.terminate()

    let turnedApp = try openTasks()
    let upright = turnedApp.windows.firstMatch.frame.width
    XCUIDevice.shared.orientation = .landscapeLeft
    let turned = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in turnedApp.windows.firstMatch.frame.width > upright }, object: nil)
    if waited(turned, 15) == .completed {
      keepScreenshot("today, landscape")
    } else {
      let note = XCTAttachment(
        string: "The simulator did not turn the app to landscape (its window is \(upright) wide upright and after).")
      note.name = "landscape not seen"
      note.lifetime = .keepAlways
      add(note)
    }
    turnedApp.terminate()
  }

  // MARK: The blocker picker (slice 1e.3b, Task 5)

  /// The evidence of `native-phase-1e3b`'s Task 5, of the device's screen, reading 3747 and writing nothing: `Blocked
  /// by…` in `⋯`'s menu of a row with no blockers, the picker as it opens (the keyboard down), a search typed (`a`), a
  /// row ticked; the same in dark and at the largest text size (the large detent). Each look ends with its tick shown:
  /// the app is ended there, so no `Done` sends it. Then once more the picker opened and closed with `Done` and no tick,
  /// which sends nothing: the row's words and the server's links, read before and after, are as they were. The
  /// popover at regular width is not shown: an iPhone 17 is compact in both orientations.
  @MainActor
  func test_the_blocker_picker_looks() async throws {
    let server = try tasksServer()
    let appearance = XCUIDevice.shared.appearance
    addTeardownBlock { XCUIDevice.shared.appearance = appearance }
    endTheAppFirstWhenDone()
    let title = "Fix the bike"
    let linksBefore = try await server.links()

    XCUIDevice.shared.appearance = .light
    let app = try openTasks()
    try lookAtThePicker(of: title, in: app, named: "")
    app.terminate()

    XCUIDevice.shared.appearance = .dark
    let dark = try openTasks()
    try lookAtThePicker(of: title, in: dark, named: ", dark")
    dark.terminate()
    XCUIDevice.shared.appearance = .light

    let largest = try openTasks(arguments: [
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ])
    // A row at the list's top: `Open`'s rows are below the screen at this size. `Pack the bag` has no blockers.
    try lookAtThePicker(of: "Pack the bag", onOpen: false, in: largest, named: ", largest text")
    largest.terminate()

    let linksBeforeDone = try await server.links()
    XCTAssertEqual(linksBeforeDone, linksBefore, "the ended looks sent nothing")
    let closing = try openTasks()
    try openThePickerAndCloseItWithNoTick(of: title, in: closing)
    closing.terminate()
    let linksAfter = try await server.links()
    XCTAssertEqual(linksAfter, linksBefore, "nothing was sent: the links are as they were")
  }

  /// On `Open` (or `Today`), `title`'s `⋯` menu, then its picker: opened, searched, `Call the bank` ticked; each step
  /// kept as a screenshot named with `suffix`. It ends with the tick on screen: the caller ends the app.
  @MainActor
  private func lookAtThePicker(
    of title: String, onOpen: Bool = true, in app: XCUIApplication, named suffix: String
  ) throws {
    if onOpen { app.collectionViews.buttons["Open"].tap() }
    let row = words(title, prefix: true, in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    let more = app.buttons["Actions for \(title)"]
    XCTAssertTrue(more.waitForExistence(timeout: 10))
    more.tap()
    let blockedBy = app.buttons["Blocked by…"]
    // From the accessibility sizes the menu is taller than the screen: its third group is scrolled to.
    var scrolls = 0
    while !blockedBy.waitForExistence(timeout: 3), scrolls < 4 {
      app.staticTexts["Another day"].firstMatch.swipeUp()
      scrolls += 1
    }
    XCTAssertTrue(blockedBy.exists, "⋯'s menu holds Blocked by…")
    keepScreenshot("menu with blocked by\(suffix)")
    blockedBy.tap()

    let bar = app.navigationBars["Blocked by"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10), "the picker")
    let option = app.cells.containing(.staticText, identifier: "Call the bank").firstMatch
    XCTAssertTrue(option.waitForExistence(timeout: 10), "its list, filled")
    XCTAssertFalse(app.keyboards.firstMatch.exists, "the keyboard down as it opens")
    keepScreenshot("picker\(suffix)")

    let field = app.searchFields["Search Blocked by"]
    XCTAssertTrue(field.waitForExistence(timeout: 10), "the search field")
    field.tap()
    field.typeText("a")
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
    keepScreenshot("picker, search a\(suffix)")

    // A match near the list's top, above the keyboard.
    let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: option)
    XCTAssertEqual(waited(hittable, 10), .completed, "Call the bank can be touched")
    option.tap()
    let ticked = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: option)
    XCTAssertEqual(waited(ticked, 10), .completed, "the row ticked: \(option.debugDescription)")
    keepScreenshot("picker, a row ticked\(suffix)")
  }

  /// On `Open`, `title`'s picker opened and its list filled, then `Done` with nothing ticked: it closes with no notice
  /// and the row's words and line are as they were.
  @MainActor
  private func openThePickerAndCloseItWithNoTick(of title: String, in app: XCUIApplication) throws {
    app.collectionViews.buttons["Open"].tap()
    let row = words(title, prefix: true, in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    let labelBefore = row.label
    let more = app.buttons["Actions for \(title)"]
    XCTAssertTrue(more.waitForExistence(timeout: 10))
    more.tap()
    let blockedBy = app.buttons["Blocked by…"]
    XCTAssertTrue(blockedBy.waitForExistence(timeout: 10), "⋯'s menu holds Blocked by…")
    blockedBy.tap()

    let bar = app.navigationBars["Blocked by"]
    XCTAssertTrue(bar.waitForExistence(timeout: 10), "the picker")
    let option = app.cells.containing(.staticText, identifier: "Call the bank").firstMatch
    XCTAssertTrue(option.waitForExistence(timeout: 10), "its list, filled")
    XCTAssertFalse(option.isSelected, "nothing ticked")
    bar.buttons["Done"].tap()
    XCTAssertTrue(bar.waitForNonExistence(timeout: 10), "closed")
    XCTAssertFalse(app.buttons["Undo"].waitForExistence(timeout: 3), "nothing changed: no notice")
    XCTAssertEqual(words(title, prefix: true, in: app).label, labelBefore, "the row's words and line unchanged")
  }

  // MARK: Helpers

  private func tasksServer() throws -> SeededServer {
    SeededServer(base: try Wrapper.value("DAYTHREAD_TASKS_SERVER_URL"))
  }

  /// The app on the Tasks server, a store of its own, on the Tasks tab with `Today`'s rows drawn.
  @MainActor
  private func openTasks(arguments: [String] = []) throws -> XCUIApplication {
    let app = XCUIApplication.daythread(server: try tasksServer().base, store: Wrapper.storeName())
    app.launchArguments += arguments
    app.launch()
    let tab = app.tabBars.buttons["Tasks"]
    XCTAssertTrue(tab.waitForExistence(timeout: 30))
    tab.tap()
    XCTAssertTrue(app.buttons["Mark Pack the bag done"].waitForExistence(timeout: 30), "Today's rows")
    return app
  }

  /// A row's words as VoiceOver reads them: one element, `label` (or starting with it), inside the list. UI
  /// automation also lists the text drawn inside it (`Plan me today` inside `Plan me today, Unscheduled`), a static
  /// text VoiceOver never meets: only the element of the words is matched.
  @MainActor
  private func words(_ label: String, prefix: Bool = false, in app: XCUIApplication) -> XCUIElement {
    let predicate = NSPredicate(format: prefix ? "label BEGINSWITH %@" : "label == %@", label)
    return app.collectionViews.firstMatch.otherElements.matching(predicate).firstMatch
  }

  /// An Upcoming day's header.
  @MainActor
  private func header(_ title: String, in app: XCUIApplication) -> XCUIElement {
    app.collectionViews.firstMatch.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title))
      .firstMatch
  }

  /// `⋯` of the row with these words tapped, then the item with this title.
  @MainActor
  private func choose(_ item: String, fromTheMenuOf title: String, in app: XCUIApplication) throws {
    let more = app.buttons["Actions for \(title)"]
    XCTAssertTrue(more.waitForExistence(timeout: 10), "\(title)'s ⋯")
    more.tap()
    let choice = app.buttons[item]
    XCTAssertTrue(choice.waitForExistence(timeout: 10), "⋯'s menu holds \(item)")
    choice.tap()
  }

  /// The notice's `Undo`, tapped as soon as it is there: an action's notice lives 8 seconds (`Notice.Kind.done`).
  @MainActor
  private func tapUndo(in app: XCUIApplication) {
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.waitForExistence(timeout: 5), "the notice offers Undo")
    undo.tap()
  }

  /// A row's trailing swipe opened as a person does it: a press, a drag of 220 points leftwards, let go (UI
  /// automation's `swipeLeft()` opens no list's swipe).
  @MainActor
  private func openSwipe(of row: XCUIElement, in app: XCUIApplication) {
    let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: row)
    XCTAssertEqual(waited(hittable, 10), .completed, "the row \(row) can be touched")
    let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
    start.press(
      forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -220, dy: 0)), withVelocity: .slow,
      thenHoldForDuration: 0)
    XCTAssertTrue(swipeMore(in: app).waitForExistence(timeout: 5), "the swipe opens")
  }

  /// The swipe's own `More`, inside the list (the navigation bar's overflow button has the same name).
  @MainActor
  private func swipeMore(in app: XCUIApplication) -> XCUIElement {
    app.collectionViews.firstMatch.buttons["More"]
  }

  /// The open swipe's action with this title: the one level with its `More` (the control's segment of the same name
  /// is not), at the trailing edge, right of `More`.
  @MainActor
  private func swipeAction(_ title: String, in app: XCUIApplication) throws -> XCUIElement {
    let more = swipeMore(in: app).frame
    let candidates = app.collectionViews.firstMatch.buttons.matching(identifier: title).allElementsBoundByIndex
    let found = candidates.first { abs($0.frame.midY - more.midY) < 1 && $0.frame.minX >= more.maxX - 1 }
    return try XCTUnwrap(
      found, "the swipe's \(title), level with its More (\(more)); found \(candidates.map(\.frame)); \(app.debugDescription)")
  }

  /// The context menu's `Another day`: shown inline, or a submenu opened.
  @MainActor
  private func showAnotherDay(in app: XCUIApplication) throws {
    if app.buttons["Pick date…"].exists { return }
    let submenu = app.buttons["Another day"]
    XCTAssertTrue(submenu.waitForExistence(timeout: 5), "Another day in the menu")
    submenu.tap()
    XCTAssertTrue(app.buttons["Pick date…"].waitForExistence(timeout: 5), "Another day's items")
  }

  /// Waits up to `timeout` seconds for the navigation bar's height to satisfy `holds`.
  @MainActor
  private func waitForBar(_ app: XCUIApplication, timeout: TimeInterval = 10, _ holds: @escaping (CGFloat) -> Bool)
    -> Bool
  {
    let bar = app.navigationBars.firstMatch
    let check = NSPredicate { _, _ in bar.exists && holds(bar.frame.height) }
    return waited(XCTNSPredicateExpectation(predicate: check, object: nil), timeout) == .completed
  }

  /// `XCTWaiter`'s wait for one expectation, callable from an async test (the class method is not).
  private func waited(_ expectation: XCTestExpectation, _ timeout: TimeInterval) -> XCTWaiter.Result {
    XCTWaiter.wait(for: [expectation], timeout: timeout)
  }

  /// `Another day`'s items as a Tasks row offers them (`anotherDayItems`): `Tomorrow`, then `Words.anotherDay`.
  private static func allDays(_ today: Date) -> [(label: String, days: Int)] {
    [("Tomorrow", 1)] + Words.anotherDay(today)
  }

  /// The first day after tomorrow `Another day` offers, else `Tomorrow` (on a Sunday it offers no other).
  private static func dayAfterTomorrow(_ today: Date) -> (label: String, days: Int) {
    Words.anotherDay(today).first ?? ("Tomorrow", 1)
  }

  /// The last day `Another day` offers after tomorrow, else `Tomorrow`.
  private static func lastAnotherDay(_ today: Date) -> (label: String, days: Int) {
    Words.anotherDay(today).last ?? ("Tomorrow", 1)
  }

  // MARK: Putting the seed back

  /// The app ended in a synchronous teardown block of its own, before a block added earlier asks the server: an async
  /// teardown block on the main actor never runs after a failure that stopped the test, and the run then hangs in
  /// `Tear Down` (`DraftUITests`).
  private func endTheAppFirstWhenDone() {
    addTeardownBlock { XCUIApplication().terminate() }
  }

  /// Runs `restore` when the test ends, after the app has ended; a restore that fails stops the class.
  private func restoreWhenDone(_ what: String, _ restore: @escaping @Sendable () async throws -> Void) {
    let testName = name
    let server = try? tasksServer()
    addTeardownBlock {
      do {
        try await restore()
      } catch {
        let said = "\(testName) could not put \(what) back (\(error))"
        Self.seedChangedBy.withLock { if $0 == nil { $0 = said } }
        // Once more if the first try fails: a server blip would let the class run on a changed seed after a restart.
        var marked = (try? await server?.markSeedChanged(said, page: "tasks-seed-changed")) != nil
        if !marked { marked = (try? await server?.markSeedChanged(said, page: "tasks-seed-changed")) != nil }
        XCTFail("\(said); the seed is changed for the rest of this run\(marked ? "" : " (the server was not told)")")
      }
    }
    endTheAppFirstWhenDone()
  }

  /// A to-do planned on no day: when not so, the server's `undo` of the last operation (the action this test left).
  private func undoTheLastWhenDone(_ title: String, plannedOn day: String?, on server: SeededServer) {
    restoreWhenDone(title) {
      guard try await server.plannedDay(of: title) != day else { return }
      let held = try await server.workspace().workspace
      guard let operation = (held["undo"] as? [String: Any])?["operationId"] as? String else {
        throw RestoreFailed("the workspace names no operation to undo")
      }
      try await server.require(["type": "undo", "targetOperationId": operation])
      try await server.requireSoon("\(title) planned on \(day ?? "no day")") {
        try await server.plannedDay(of: title) == day
      }
    }
  }

  /// A to-do planned on `day`: when not so, or set aside, `plan-task` on that day, which also ends the set aside.
  private func planWhenDone(_ title: String, on day: String, server: SeededServer) {
    restoreWhenDone(title) {
      let planned = try await server.plannedDay(of: title)
      let paused = try await server.paused(title)
      guard planned != day || paused else { return }
      try await server.require(["type": "plan-task", "taskId": try await server.taskId(title), "date": day])
      try await server.requireSoon("\(title) planned on \(day), not set aside") {
        let plannedNow = try await server.plannedDay(of: title)
        let pausedNow = try await server.paused(title)
        return plannedNow == day && !pausedNow
      }
    }
  }

  /// A to-do set aside: when not so, `not-today` from its planned day (else today).
  private func putAsideWhenDone(_ title: String, on server: SeededServer) {
    restoreWhenDone(title) {
      let isPaused = try await server.paused(title)
      guard !isPaused else { return }
      let day = try await server.plannedDay(of: title) ?? Words.iso(try Wrapper.today())
      try await server.require(["type": "not-today", "taskId": try await server.taskId(title), "date": day])
      try await server.requireSoon("\(title) set aside") { try await server.paused(title) }
    }
  }

  /// An open to-do ticked by the test: reopened (`task-status` open) and waited for.
  private func reopenWhenDone(_ title: String, on server: SeededServer) {
    restoreWhenDone(title) {
      guard try await server.status(of: title) != "open" else { return }
      try await server.require([
        "type": "task-status", "taskId": try await server.taskId(title), "status": "open",
        "today": Words.iso(try Wrapper.today()),
      ])
      try await server.requireSoon("\(title) open") { try await server.status(of: title) == "open" }
    }
  }

  /// The screen as it is now, kept in the test's results under `name` (the evidence of `tests/evidence/`): the
  /// device's screen, so a menu, a sheet and the notice are in it.
  @MainActor
  private func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}

extension SeededServer {
  /// What a client sees of the to-do with these words: its status, whether it is set aside, the day it is planned on.
  fileprivate func state(of title: String) async throws -> String {
    let found = try await task(title)
    let planned = try await plannedDay(of: title)
    return "\(found["status"] ?? "?") paused \(found["paused"] ?? "?") planned \(planned ?? "none")"
  }
}

extension SeededServer {
  /// The workspace's links as the server holds them, each `blocked<blocker`, in order.
  fileprivate func links() async throws -> [String] {
    let held = try await workspace().workspace
    return ((held["links"] as? [[String: Any]]) ?? []).map {
      "\($0["blockedId"] as? String ?? "?")<\($0["blockerId"] as? String ?? "?")"
    }
  }

  /// The id of the to-do with these words.
  fileprivate func taskId(_ title: String) async throws -> String {
    let found = try await task(title)
    guard let id = found["id"] as? String else { throw RestoreFailed("\(title) has no id") }
    return id
  }
}
