import Synchronization
import XCTest

/// What the classes that run on the repeats server (`native/scripts/ui-test.sh`, port 3749) share: one seed, so one
/// mark of its change. `RepeatBlockerUITests` (the Tasks rows) and `DayRowSheetsUITests` (the day page's rows) both
/// write to it and put it back.
enum RepeatsSeed {
  /// The first test whose restore could not put the seed back, and why: every later test of either class stops in
  /// `setUp`, naming it. Set once. Also written to the seeded server (`SeededServer.markSeedChanged`): the test runner
  /// is restarted after a failure in an async test, which forgets this.
  static let changedBy = Mutex<String?>(nil)
}

/// A test class on the repeats server: its helpers to reach a row, open and close the two sheets, and put the seed
/// back when a test ends.
protocol RepeatsSeedTests: XCTestCase {}

extension RepeatsSeedTests {
  func repeatsServer() throws -> SeededServer {
    SeededServer(base: try Wrapper.value("DAYTHREAD_REPEATS_SERVER_URL"))
  }

  /// One of the editor's menu pickers, a pop-up button read as `<row>, <value>`.
  @MainActor
  func picker(_ row: String, in app: XCUIApplication) -> XCUIElement {
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(row), ")).firstMatch
  }

  /// The picker of `row` opened once it takes a touch (the form is held while a change is out), then `value` chosen.
  @MainActor
  func pick(_ value: String, from row: String, in app: XCUIApplication) throws {
    let control = picker(row, in: app)
    XCTAssertTrue(waitUntilEnabled(control), "\(row) can be changed")
    control.tap()
    let item = app.buttons[value]
    XCTAssertTrue(item.waitForExistence(timeout: 10), "\(row)'s menu holds \(value)")
    item.tap()
  }

  /// The sheet's `Done`, and the sheet gone.
  @MainActor
  func closeEditor(in app: XCUIApplication) {
    let bar = app.navigationBars["Repeat"]
    bar.buttons["Done"].tap()
    XCTAssertTrue(bar.waitForNonExistence(timeout: 10), "the editor closed")
  }

  /// Drags the Tasks list a little at a time (down when the element stands above the bar, else up) until the element is
  /// wholly between the navigation bar and the tab bar and takes a touch: today's page holds more rows than the
  /// screen, and at the largest text size a row is about a third of it.
  @MainActor
  func reach(
    _ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
  ) throws {
    let list = app.collectionViews.firstMatch
    XCTAssertTrue(list.waitForExistence(timeout: 10), "the list", file: file, line: line)
    for _ in 0..<12 {
      // Read at once first: a predicate's wait of a second can end before it is evaluated again.
      if onScreen(element, in: app) || waitUntil(timeout: 2, { self.onScreen(element, in: app) }) { return }
      let down = element.exists && element.frame.minY < app.navigationBars.firstMatch.frame.maxY
      let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
      start.press(
        forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: down ? 220 : -220)), withVelocity: .slow,
        thenHoldForDuration: 0.1)
    }
    XCTAssertTrue(
      onScreen(element, in: app), "\(element) on screen: \(element.exists ? "\(element.frame)" : "none")",
      file: file, line: line)
  }

  /// Whether the element takes a touch and is wholly under the navigation bar and above the tab bar. The frame is
  /// compared first and `isHittable` asked only of an element between the bars: for a row half under the tab bar
  /// XCUITest sometimes cannot determine hittability and fails the test instead of answering false.
  @MainActor
  func onScreen(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
    guard element.exists else { return false }
    let top = app.navigationBars.firstMatch.frame.maxY
    let tabs = app.tabBars.firstMatch
    let bottom = tabs.exists ? tabs.frame.minY : app.windows.firstMatch.frame.maxY
    guard element.frame.minY >= top - 1 && element.frame.maxY <= bottom + 1 else { return false }
    return element.isHittable
  }

  /// A day page's line after a jump: on screen, and with `atAThird` its words' top within 30 points of a third of the
  /// way down the list's area (the row's top stands there; its words a few points lower). Without it, only on screen:
  /// a short page cannot bring a line that far down (the jump goes as far as the content allows).
  @MainActor
  func landed(_ line: XCUIElement, atAThird: Bool, in app: XCUIApplication) -> Bool {
    onScreen(line, in: app) && (!atAThird || abs(line.frame.minY - Self.thirdDown(in: app)) < 30)
  }

  /// A third of the way down the list's area under the navigation bar and above the tab bar: where a jump puts a row's
  /// top (`MorningUITests`).
  @MainActor
  static func thirdDown(in app: XCUIApplication) -> CGFloat {
    let top = app.navigationBars.firstMatch.frame.maxY
    let tabs = app.tabBars.firstMatch
    let bottom = tabs.exists ? tabs.frame.minY : app.windows.firstMatch.frame.maxY
    return top + (bottom - top) / 3
  }

  /// The picker's row with these words: a cell labelled with them (then `, <reason>` when it has one). The Tasks rows
  /// behind the sheet hold the same words as static text but their cells have no label, so the label tells them apart.
  @MainActor
  func option(_ title: String, in app: XCUIApplication) -> XCUIElement {
    app.cells.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", title, "\(title), ")).firstMatch
  }

  /// A picker row tapped once it takes a touch, and its check waited for: a tap that follows the sheet's opening can
  /// be lost, so nothing goes on before the row reads selected.
  @MainActor
  func tick(_ row: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line)
    throws
  {
    XCTAssertTrue(waitUntilHittable(row), "\(row) can be touched", file: file, line: line)
    row.tap()
    XCTAssertTrue(
      waitUntil { row.exists && row.isSelected }, "the row ticked: \(row.debugDescription)", file: file, line: line)
  }

  /// The notice's `Undo`, tapped as soon as it is there: an action's notice lives 8 seconds.
  @MainActor
  func tapUndo(in app: XCUIApplication) {
    let undo = app.buttons["Undo"]
    XCTAssertTrue(undo.waitForExistence(timeout: 5), "the notice offers Undo")
    undo.tap()
  }

  /// A row's trailing swipe opened as a person does it: a press, a drag of 220 points leftwards, let go.
  @MainActor
  func openSwipe(of row: XCUIElement, in app: XCUIApplication) {
    XCTAssertTrue(waitUntilHittable(row), "the row \(row) can be touched")
    let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
    start.press(
      forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -220, dy: 0)), withVelocity: .slow,
      thenHoldForDuration: 0)
    XCTAssertTrue(swipeMore(in: app).waitForExistence(timeout: 5), "the swipe opens")
  }

  /// The swipe's own `More`, inside the list (the navigation bar's overflow button has the same name).
  @MainActor
  func swipeMore(in app: XCUIApplication) -> XCUIElement {
    app.collectionViews.firstMatch.buttons["More"]
  }

  @MainActor
  func waitUntilEnabled(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
    waitUntil(timeout: timeout) { element.exists && element.isEnabled }
  }

  @MainActor
  func waitUntilHittable(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
    waitUntil(timeout: timeout) { element.exists && element.isHittable }
  }

  /// Waits up to `timeout` seconds for `holds`.
  @MainActor
  func waitUntil(timeout: TimeInterval = 10, _ holds: @escaping () -> Bool) -> Bool {
    let check = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in holds() }, object: nil)
    return XCTWaiter.wait(for: [check], timeout: timeout) == .completed
  }

  // MARK: Putting the seed back

  /// The app ended in a synchronous teardown block of its own, before a block added earlier asks the server: an async
  /// teardown block on the main actor never runs after a failure that stopped the test, and the run then hangs in
  /// `Tear Down` (`DraftUITests`).
  func endTheAppFirstWhenDone() {
    addTeardownBlock { XCUIApplication().terminate() }
  }

  /// Runs `restore` when the test ends, after the app has ended; a restore that fails stops the class.
  func restoreWhenDone(_ what: String, _ restore: @escaping @Sendable () async throws -> Void) {
    let testName = name
    let server = try? repeatsServer()
    addTeardownBlock {
      do {
        try await restore()
      } catch {
        let said = "\(testName) could not put \(what) back (\(error))"
        RepeatsSeed.changedBy.withLock { if $0 == nil { $0 = said } }
        // Once more if the first try fails: a server blip would let the class run on a changed seed after a restart.
        var marked = (try? await server?.markSeedChanged(said, page: "repeats-seed-changed")) != nil
        if !marked { marked = (try? await server?.markSeedChanged(said, page: "repeats-seed-changed")) != nil }
        XCTFail("\(said); the seed is changed for the rest of this run\(marked ? "" : " (the server was not told)")")
      }
    }
    endTheAppFirstWhenDone()
  }

  /// The seed's repeats, when a test changed them: `Repeat me` with none (`set-todo-repeat` of `null`) and `Stop
  /// repeating` daily, interval 1, from its day, no end (its rule sent again), read back from the server.
  func putTheSeedBackWhenDone() {
    guard let server = try? repeatsServer() else { return endTheAppFirstWhenDone() }
    restoreWhenDone("the repeats of Repeat me and Stop repeating") {
      let today = Words.iso(try Wrapper.today())
      let at = ISO8601DateFormatter.withFractionalSeconds.string(from: Date())
      if try await !server.repeatRecords(of: "Repeat me").isEmpty {
        try await server.require([
          "type": "set-todo-repeat", "taskId": try await server.repeatsTaskId("Repeat me"), "repeat": NSNull(),
          "today": today, "at": at,
        ])
      }
      if try await !server.holdsTheSeedsDailyRepeat() {
        try await server.require([
          "type": "set-todo-repeat", "taskId": try await server.repeatsTaskId("Stop repeating"),
          "repeat": ["every": "day", "interval": 1, "from": "schedule"], "today": today, "at": at,
        ])
      }
      try await server.requireSoon("Repeat me with no repeat and Stop repeating daily") {
        let none = try await server.repeatRecords(of: "Repeat me").isEmpty
        let daily = try await server.holdsTheSeedsDailyRepeat()
        return none && daily
      }
    }
  }

  /// The seed's links (`ui-test.sh`), in order, as `blockerLinks()` words them.
  static var seedLinks: [String] {
    [
      "Hang the shelf < Order tiles", "Hang the shelf < Measure the wall", "Mount the mirror < Buy paint",
      "Sand the door < Fix the door",
    ]
  }

  /// The seed's four links, when a test changed them: every other link taken off its to-do and any of the four that is
  /// missing added again (`link-tasks`), then read back in order. A link added again goes last, so a seed link a test
  /// took off cannot be put back in its place: the read-back then fails and stops the class.
  func putTheLinksBackWhenDone() {
    guard let server = try? repeatsServer() else { return endTheAppFirstWhenDone() }
    let seedLinks = Self.seedLinks
    restoreWhenDone("the seed's links") {
      let at = ISO8601DateFormatter.withFractionalSeconds.string(from: Date())
      let held = try await server.blockerLinkIds()
      var wanted: [(blocked: String, blocker: String)] = []
      for words in seedLinks {
        let titles = words.components(separatedBy: " < ")
        wanted.append((try await server.repeatsTaskId(titles[0]), try await server.repeatsTaskId(titles[1])))
      }
      let isWanted = { (link: (blocked: String, blocker: String)) in
        wanted.contains { $0.blocked == link.blocked && $0.blocker == link.blocker }
      }
      let extra = held.filter { !isWanted($0) }
      for blocked in Set(extra.map(\.blocked)) {
        try await server.require([
          "type": "link-tasks", "taskId": blocked, "add": [String](),
          "remove": extra.filter { $0.blocked == blocked }.map(\.blocker), "at": at,
        ])
      }
      for link in wanted where !held.contains(where: { $0.blocked == link.blocked && $0.blocker == link.blocker }) {
        try await server.require([
          "type": "link-tasks", "taskId": link.blocked, "add": [link.blocker], "remove": [String](), "at": at,
        ])
      }
      try await server.requireSoon("the seed's four links, in order") {
        try await server.blockerLinks() == seedLinks
      }
    }
  }

  /// The screen as it is now, kept in the test's results under `name` (the evidence of `tests/evidence/`): the
  /// device's screen, so a menu, a sheet and the notice are in it.
  @MainActor
  func keepScreenshot(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}

extension ISO8601DateFormatter {
  /// `Date.toISOString()`'s form, the command's `at`.
  static var withFractionalSeconds: ISO8601DateFormatter {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }
}

extension SeededServer {
  /// The id of the to-do with these words.
  func repeatsTaskId(_ title: String) async throws -> String {
    let found = try await task(title)
    guard let id = found["id"] as? String else { throw RestoreFailed("\(title) has no id") }
    return id
  }

  /// The repeat records the server holds for the to-do with these words (`workspace.todoRepeats`).
  func repeatRecords(of title: String) async throws -> [[String: Any]] {
    let taskId = try await repeatsTaskId(title)
    let records = try await workspace().workspace["todoRepeats"] as? [[String: Any]] ?? []
    return records.filter { $0["taskId"] as? String == taskId }
  }

  /// The links the server holds (`workspace.links`), in order, as ids.
  func blockerLinkIds() async throws -> [(blocked: String, blocker: String)] {
    Self.linkIds(in: try await workspace().workspace)
  }

  /// The links the server holds, in order, each `<blocked> < <blocker>` by the to-dos' words (`?` for an id of none),
  /// from one reading of the workspace.
  func blockerLinks() async throws -> [String] {
    let held = try await workspace().workspace
    let tasks = held["tasks"] as? [[String: Any]] ?? []
    let title = { (id: String) in
      tasks.first { $0["id"] as? String == id }?["title"] as? String ?? "?"
    }
    return Self.linkIds(in: held).map { "\(title($0.blocked)) < \(title($0.blocker))" }
  }

  private static func linkIds(in workspace: [String: Any]) -> [(blocked: String, blocker: String)] {
    let held = workspace["links"] as? [[String: Any]] ?? []
    return held.map { ($0["blockedId"] as? String ?? "?", $0["blockerId"] as? String ?? "?") }
  }

  /// Whether `Stop repeating` repeats as seeded: one record, daily, interval 1, from its day, no weekdays, no end.
  func holdsTheSeedsDailyRepeat() async throws -> Bool {
    let records = try await repeatRecords(of: "Stop repeating")
    guard records.count == 1, let record = records.first else { return false }
    return record["every"] as? String == "day" && record["interval"] as? Int == 1
      && record["from"] as? String == "schedule" && record["weekdays"] == nil
      && (record["until"] == nil || record["until"] is NSNull)
  }
}
