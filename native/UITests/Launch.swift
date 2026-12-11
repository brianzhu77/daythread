import Foundation
import XCTest

extension XCUIApplication {
  /// The app against `server`, on its own store `store`, in English as written in the United States, so the titles
  /// read the same on every machine.
  static func daythread(server: String, store: String) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = [
      "-DaythreadServerURL", server,
      "-DaythreadStoreName", store,
      "-AppleLanguages", "(en)",
      "-AppleLocale", "en_US",
    ]
    return app
  }

  /// The circle of the to-do with these words.
  func circle(_ title: String) -> XCUIElement {
    buttons["Complete \(title)"]
  }

  /// The page's lines (each a text view, its value the line's words), top to bottom as they are on screen.
  var lines: [XCUIElement] {
    // The list keeps some rows it has scrolled past or made ahead of time; only those on the screen count.
    let screen = windows.firstMatch.frame
    return textViews.allElementsBoundByIndex
      .filter { $0.exists && screen.intersects($0.frame) }
      .sorted { $0.frame.minY < $1.frame.minY }
  }

  /// The line with these words.
  func line(_ words: String) -> XCUIElement {
    textViews.matching(NSPredicate(format: "value == %@", words)).firstMatch
  }

  /// Waits up to `timeout` seconds for the line with these words, scrolling down the page for it: the list holds no
  /// row it has not scrolled to.
  func waitForLine(_ words: String, timeout: TimeInterval = 30) -> Bool {
    let line = line(words)
    let deadline = Date().addingTimeInterval(timeout)
    repeat {
      if line.waitForExistence(timeout: 1) { return true }
      if collectionViews.firstMatch.exists { collectionViews.firstMatch.swipeUp() }
    } while Date() < deadline
    return line.exists
  }

  /// The line that has the keyboard.
  var focusedLine: XCUIElement {
    textViews.matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
  }

  /// Puts the caret on a line of its own at the end of the page, as he would: the page scrolled to its end, a tap in
  /// the space under the last line (or, with no space left above the tab bar, at the end of that line) puts it at that
  /// line's end, and Return there starts a new one when that line has words. Returns the line.
  @discardableResult
  func startLineAtTheEnd(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
    let list = collectionViews.firstMatch
    var end = lines.last?.frame.maxY
    for _ in 0..<5 {
      list.swipeUp()
      let now = lines.last?.frame.maxY
      if now == end { break }
      end = now
    }
    guard let last = lines.last else {
      XCTFail("the page has no lines", file: file, line: line)
      return focusedLine
    }
    let bottom = tabBars.firstMatch.exists ? tabBars.firstMatch.frame.minY : list.frame.maxY
    if last.frame.maxY + 44 < bottom {
      list.coordinate(withNormalizedOffset: .zero)
        .withOffset(CGVector(dx: list.frame.width / 2, dy: last.frame.maxY - list.frame.minY + 30)).tap()
    } else {
      last.tapAtTheEnd()
    }
    let focused = focusedLine
    XCTAssertTrue(focused.waitForExistence(timeout: 5), "a tap under the last line puts the caret there", file: file, line: line)
    useKeyboard(.english, file: file, line: line)
    if (focused.value as? String).map({ !$0.isEmpty }) == true { focused.typeText("\n") }
    return focusedLine
  }

  /// Scrolls the page back to its top, where the day's header and its status line are: the list keeps no header it
  /// has scrolled away. Dragging the page down also puts the keyboard away, as it does for him.
  func scrollToTheTop() {
    let title = buttons.matching(NSPredicate(format: "label ENDSWITH %@", ". Choose a date")).firstMatch
    for _ in 0..<6 where !(title.exists && title.isHittable) {
      collectionViews.firstMatch.swipeDown()
    }
  }

  /// Waits until the keyboard is up and its frame is the same on two reads in a row: an aimed touch lands where it was
  /// aimed (the page moves under a keyboard coming up).
  func waitForTheKeyboardToSettle(timeout: TimeInterval = 10) -> Bool {
    let keyboard = keyboards.firstMatch
    let screen = windows.firstMatch.frame
    var last: CGRect?
    let settled = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in
        guard keyboard.exists else {
          last = nil
          return false
        }
        let now = keyboard.frame
        defer { last = now }
        // Up: its top inside the window, not at or below the window's bottom.
        return now == last && now.height > 0 && now.minY < screen.maxY
      }, object: nil)
    return XCTWaiter.wait(for: [settled], timeout: timeout) == .completed
  }

  /// Taps the software keyboard's keys for `letters`, one by one, so the keyboard's input method composes them.
  func tapKeys(_ letters: String) {
    for letter in letters { keyboards.keys[String(letter)].tap() }
  }

  /// A software keyboard the simulator has (Settings, Keyboards), told apart by its Delete key's name.
  enum Keyboard: String {
    case english = "delete"
    case pinyin = "删除"
  }

  /// Turns the software keyboard to `keyboard` with its globe key. The simulator keeps the last one used, and another
  /// test (or a person) may have left it on another, where words typed in English would be composed into Chinese.
  func useKeyboard(_ keyboard: Keyboard, file: StaticString = #filePath, line: UInt = #line) {
    let delete = keyboards.keys["delete"]
    let globe = buttons["Next keyboard"]
    XCTAssertTrue(globe.waitForExistence(timeout: 5), "the software keyboard is up", file: file, line: line)
    for _ in 0..<4 where !(delete.exists && delete.label == keyboard.rawValue) {
      globe.tap()
    }
    XCTAssertEqual(delete.label, keyboard.rawValue, "the \(keyboard) keyboard", file: file, line: line)
  }
}

extension XCUIElement {
  /// A tap at the end of the line's words (a line of one row: its trailing edge).
  func tapAtTheEnd() {
    coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
  }

  /// A tap at the start of the line's words.
  func tapAtTheStart() {
    coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5)).tap()
  }
}

extension XCUIElement {
  /// Waits for the element's accessibility value to be `value`.
  @discardableResult
  func waitForValue(_ value: String, timeout: TimeInterval = 30) -> Bool {
    let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: self)
    return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
  }
}

/// What `native/scripts/ui-test.sh` hands the test runner (`TEST_RUNNER_` variables arrive without the prefix).
enum Wrapper {
  static func value(_ name: String) throws -> String {
    guard let value = ProcessInfo.processInfo.environment[name], !value.isEmpty else {
      throw XCTSkip("\(name) is not set: run the UI tests through native/scripts/ui-test.sh, which starts the server")
    }
    return value
  }

  /// A store name of its own for each run; the wrapper removes stores named this way when it finishes.
  static func storeName() -> String { "test-\(UUID().uuidString)" }

  /// The seeded server's today, as a date at midnight UTC.
  static func today() throws -> Date {
    let text = try value("DAYTHREAD_TODAY")
    // Set but unreadable is the wrapper's mistake: it fails the test rather than skipping it.
    return try XCTUnwrap(
      try? Date(text + "T00:00:00Z", strategy: .iso8601), "DAYTHREAD_TODAY is not a date: \(text)")
  }
}

/// The day's title as the app writes it in English for the United States ("Wednesday, Nov 25"): `days` after `today`.
func dayTitle(_ today: Date, adding days: Int = 0) -> String {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  let day = calendar.date(byAdding: .day, value: days, to: today)!
  let style = Date.FormatStyle(
    date: .omitted, time: .omitted, locale: Locale(identifier: "en_US"), calendar: calendar, timeZone: .gmt
  )
  .weekday(.wide).month(.abbreviated).day()
  return day.formatted(style)
}

/// The day header's title button as VoiceOver reads it in English for the United States, `days` after `today`: the
/// relative word when there is one, the web's short title ("Wed, Nov 25"), and what the button does.
func dayHeader(_ today: Date, adding days: Int = 0) -> String {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  let day = calendar.date(byAdding: .day, value: days, to: today)!
  let style = Date.FormatStyle(
    date: .omitted, time: .omitted, locale: Locale(identifier: "en_US"), calendar: calendar, timeZone: .gmt
  )
  .weekday(.abbreviated).month(.abbreviated).day()
  let relative = [-1: "Yesterday, ", 0: "Today, ", 1: "Tomorrow, "][days] ?? ""
  return "\(relative)\(day.formatted(style)). Choose a date"
}

/// The system calendar's (`UICalendarView`) button for the day `days` after `today` in the open day picker, its month
/// turned forward with `Next Month` (twice at most) until the day is shown. Every test picks a day through this.
///
/// A day button reads its full weekday, month and day, "Today, " before the system's today, and no year, a day of the
/// next year too: read on 2026-12-06 with the picker turned to January 2027, "Thursday, December 31", "Friday,
/// January 1", "Sunday, January 10", the month's own button "Show year picker" (value "January 2027"). Only the shown
/// month's days are in the tree. The match is the whole label, so "January 1" never takes "January 10" to "January 19"
/// nor a neighbouring month's day of that number; the form with ", <year>" is taken too, should the system ever add it.
@MainActor
func calendarDay(
  _ today: Date, adding days: Int, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
) throws -> XCUIElement {
  let label = Words.calendarDayLabel(today, adding: days)
  let withYear = "\(label), \(Words.iso(today, adding: days).prefix(4))"
  let labels = [label, withYear].flatMap { [$0, "Today, \($0)"] }
  let day = app.buttons.matching(NSPredicate(format: "label IN %@", labels)).firstMatch
  let next = app.buttons["Next Month"]
  XCTAssertTrue(next.waitForExistence(timeout: 10), "the calendar", file: file, line: line)
  for _ in 0..<2 where !day.waitForExistence(timeout: 2) {
    next.tap()
  }
  return try XCTUnwrap(
    day.waitForExistence(timeout: 5) ? day : nil, "\"\(label)\" in the calendar", file: file, line: line)
}

/// The seeded server read the way any client reads it; sign-in is off there, so no session is needed.
struct SeededServer {
  let base: String

  /// Waits until the proxy this is the address of holds no command and has none on its way to the server (its
  /// `GET /proxy/idle`, which waits up to a minute itself).
  func waitUntilIdle(file: StaticString = #filePath, line: UInt = #line) async throws {
    let url = try XCTUnwrap(URL(string: "\(base)/proxy/idle"))
    var request = URLRequest(url: url)
    request.timeoutInterval = 70
    let (_, reply) = try await URLSession.shared.data(for: request)
    XCTAssertEqual((reply as? HTTPURLResponse)?.statusCode, 200, "the proxy was not idle", file: file, line: line)
  }

  /// The status of the to-do with these words on the server now; nil when it has none.
  func status(of title: String) async throws -> String? {
    let url = try XCTUnwrap(URL(string: "\(base)/api/v1/workspace"))
    let (data, _) = try await URLSession.shared.data(from: url)
    let reply = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let workspace = try XCTUnwrap(reply["workspace"] as? [String: Any])
    let tasks = try XCTUnwrap(workspace["tasks"] as? [[String: Any]])
    return tasks.first { $0["title"] as? String == title }?["status"] as? String
  }

  /// Waits up to `timeout` seconds for the server to hold the to-do with that status.
  func waitForStatus(
    of title: String, _ status: String, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line
  ) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    var last: String?
    repeat {
      last = try await self.status(of: title)
      if last == status { return }
      try await Task.sleep(for: .milliseconds(200))
    } while Date() < deadline
    XCTFail("the server has \"\(title)\" \(last ?? "missing"), not \(status)", file: file, line: line)
  }

  /// The to-do with these words on the server now.
  func task(_ title: String) async throws -> [String: Any] {
    let workspace = try await workspace().workspace
    let tasks = try XCTUnwrap(workspace["tasks"] as? [[String: Any]])
    return try XCTUnwrap(tasks.first { $0["title"] as? String == title }, "the server has no to-do \"\(title)\"")
  }

  /// The day the to-do with these words is planned on, as the server has it now (the web's `plannedOn`): the newest day
  /// page holding a plan row of it. Nil when none does.
  func plannedDay(of title: String) async throws -> String? {
    let task = try await task(title)
    let taskId = try XCTUnwrap(task["id"] as? String)
    let workspace = try await workspace().workspace
    let pages = try XCTUnwrap(workspace["pages"] as? [[String: Any]])
    func holdsPlanRow(_ blocks: [[String: Any]]) -> Bool {
      blocks.contains { block in
        let props = block["props"] as? [String: Any]
        if block["type"] as? String == "task", props?["taskId"] as? String == taskId, props?["role"] as? String == "plan" {
          return true
        }
        return holdsPlanRow(block["children"] as? [[String: Any]] ?? [])
      }
    }
    let days = try pages.compactMap { page -> String? in
      guard page["type"] as? String == "daily", page["trashedAt"] == nil || page["trashedAt"] is NSNull,
        let date = page["date"] as? String, let document = page["document"] as? String
      else { return nil }
      let blocks = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(document.utf8)) as? [[String: Any]])
      return holdsPlanRow(blocks) ? date : nil
    }
    return days.max()
  }

  /// Waits up to `timeout` seconds for the server to plan the to-do with these words on `day` (nil: on no day).
  func waitForPlannedDay(
    of title: String, _ day: String?, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line
  ) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    var last: String?
    repeat {
      last = try await plannedDay(of: title)
      if last == day { return }
      try await Task.sleep(nanoseconds: 200_000_000)
    } while Date() < deadline
    XCTFail("the server plans \"\(title)\" on \(last ?? "no day"), not \(day ?? "no day")", file: file, line: line)
  }

  /// Waits up to `timeout` seconds for the server to hold the to-do with these words set aside (`paused`).
  func waitForPaused(
    _ title: String, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line
  ) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    repeat {
      if try await task(title)["paused"] as? Bool == true { return }
      try await Task.sleep(nanoseconds: 200_000_000)
    } while Date() < deadline
    XCTFail("the server does not hold \"\(title)\" set aside", file: file, line: line)
  }

  /// Whether the server holds the to-do with these words set aside (`paused`) now.
  func paused(_ title: String) async throws -> Bool {
    try await task(title)["paused"] as? Bool == true
  }

  /// Sends `action` as a command (`POST /api/v1/commands`) on the workspace as the server has it now, as the seed does;
  /// fails unless it is applied.
  func send(_ action: [String: Any], file: StaticString = #filePath, line: UInt = #line) async throws {
    let (workspace, owner) = try await workspace()
    let revision = try XCTUnwrap(workspace["revision"] as? Int)
    let body: [String: Any] = [
      "operationId": "ui-test-command-\(UUID().uuidString.lowercased())",
      "expectedRevision": revision,
      "expectedOwner": owner,
      "action": action,
      "basis": ["baseRevision": revision, "ownRevisions": [Int](), "readsBeyond": false],
    ]
    var request = URLRequest(url: try XCTUnwrap(URL(string: "\(base)/api/v1/commands")))
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "content-type")
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (data, _) = try await URLSession.shared.data(for: request)
    let reply = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    XCTAssertEqual(
      reply?["status"] as? String, "applied", "\(action["type"] ?? ""): \(String(decoding: data, as: UTF8.self))",
      file: file, line: line)
  }

  /// Sets the to-do with these words aside again, from the day it is planned on (else `today`), when it is not: what
  /// a test that brought it back leaves the seed as it found it with.
  func setAside(_ title: String, today: String) async throws {
    let isPaused = try await paused(title)
    guard !isPaused else { return }
    let task = try await task(title)
    let taskId = try XCTUnwrap(task["id"] as? String)
    let day = try await plannedDay(of: title) ?? today
    try await send(["type": "not-today", "taskId": taskId, "date": day])
  }

  /// A line of a page as the server stores it: the block's id, its type and its words.
  struct Line: Equatable, Sendable, CustomStringConvertible {
    let id: String
    let type: String
    let words: String
    var description: String { "\(type) \"\(words)\"" }
  }

  /// The workspace as the server has it now, and the account it belongs to.
  func workspace() async throws -> (workspace: [String: Any], owner: String) {
    let url = try XCTUnwrap(URL(string: "\(base)/api/v1/workspace"))
    let (data, _) = try await URLSession.shared.data(from: url)
    let reply = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    return (try XCTUnwrap(reply["workspace"] as? [String: Any]), try XCTUnwrap(reply["owner"] as? String))
  }

  /// The document of the page with this id, as the server stores it.
  func document(of pageId: String) async throws -> String {
    let workspace = try await workspace().workspace
    let pages = try XCTUnwrap(workspace["pages"] as? [[String: Any]])
    let page = try XCTUnwrap(pages.first { $0["id"] as? String == pageId }, "the server has no page \(pageId)")
    return try XCTUnwrap(page["document"] as? String)
  }

  /// The page's lines in page order, nested lines after the line they are under.
  func lines(of pageId: String) async throws -> [Line] {
    let document = try await document(of: pageId)
    let blocks = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(document.utf8)) as? [[String: Any]])
    return Self.lines(in: blocks)
  }

  private static func lines(in blocks: [[String: Any]]) -> [Line] {
    blocks.flatMap { block -> [Line] in
      let runs = block["content"] as? [[String: Any]] ?? []
      let words = runs.compactMap { $0["text"] as? String }.joined()
      let line = Line(id: block["id"] as? String ?? "", type: block["type"] as? String ?? "", words: words)
      return [line] + lines(in: block["children"] as? [[String: Any]] ?? [])
    }
  }

  /// Waits up to `timeout` seconds for the page's lines on the server to satisfy `condition`, reading them every
  /// 200 ms; fails with the last lines read.
  func waitForLines(
    of pageId: String, timeout: TimeInterval = 5, _ what: String, file: StaticString = #filePath, line: UInt = #line,
    until condition: @Sendable ([Line]) -> Bool
  ) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    var last: [Line] = []
    repeat {
      last = try await lines(of: pageId)
      if condition(last) { return }
      try await Task.sleep(nanoseconds: 200_000_000)
    } while Date() < deadline
    XCTFail("the server's page, after \(timeout) s, not \(what): \(last)", file: file, line: line)
  }

  /// Saves the page with `document` the way the app saves one (`POST /api/v1/saves`, a `save-editor`), on the page as
  /// the server has it now: its revision and its content key read first, so the server's own rules apply.
  func save(pageId: String, document: String, file: StaticString = #filePath, line: UInt = #line) async throws {
    let (workspace, owner) = try await workspace()
    let revision = try XCTUnwrap(workspace["revision"] as? Int)
    let stored = try await self.document(of: pageId)
    let body: [String: Any] = [
      "operationId": "ui-test-save-\(UUID().uuidString.lowercased())",
      "expectedRevision": revision,
      "expectedOwner": owner,
      "action": [
        "type": "save-editor", "pageId": pageId, "expectedContent": Self.contentKey(stored),
        "document": document,
      ],
    ]
    var request = URLRequest(url: try XCTUnwrap(URL(string: "\(base)/api/v1/saves")))
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "content-type")
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (data, reply) = try await URLSession.shared.data(for: request)
    let status = (reply as? HTTPURLResponse)?.statusCode
    XCTAssertEqual(status, 200, "the save: \(String(decoding: data, as: UTF8.self))", file: file, line: line)
  }

  /// The web's `pageContentKey` (`textKey` in `src/domain/editor-document.ts`) of a page with no synced block, whose
  /// stored text is its document: the test's own copy, so the key the app sends is not checked against itself.
  static func contentKey(_ text: String) -> String {
    var h1: UInt32 = 1_779_033_703
    var h2: UInt32 = 3_144_134_277
    var h3: UInt32 = 1_013_904_242
    var h4: UInt32 = 2_773_480_762
    let units = Array(text.utf16)
    for unit in units {
      let k = UInt32(unit)
      h1 = h2 ^ ((h1 ^ k) &* 597_399_067)
      h2 = h3 ^ ((h2 ^ k) &* 2_869_860_233)
      h3 = h4 ^ ((h3 ^ k) &* 951_274_213)
      h4 = h1 ^ ((h4 ^ k) &* 2_716_044_179)
    }
    h1 = (h3 ^ (h1 >> 18)) &* 597_399_067
    h2 = (h4 ^ (h2 >> 22)) &* 2_869_860_233
    h3 = (h1 ^ (h3 >> 17)) &* 951_274_213
    h4 = (h2 ^ (h4 >> 19)) &* 2_716_044_179
    h1 ^= h2 ^ h3 ^ h4
    h2 ^= h1
    h3 ^= h1
    h4 ^= h1
    let hex = [h1, h2, h3, h4].map { String(repeating: "0", count: 8 - String($0, radix: 16).count) + String($0, radix: 16) }
    return "d:\(units.count):\(hex.joined())"
  }
}

/// A class's tests stopped because a restore did not land: every later test would meet a seed that is not the seed.
struct SeedChanged: Error, CustomStringConvertible {
  let first: String
  var description: String {
    "not run against a changed seed: \(first). Run native/scripts/ui-test.sh again: it seeds the servers afresh"
  }
}

/// A restore that did not verifiably land: the server refused it, or did not hold its result in time.
struct RestoreFailed: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}

/// Forms of the seeded server's helpers whose every outcome throws, for the UI tests' restores: `send` and the
/// `waitFor…` helpers record a failure and return, which a restore could not tell from a success.
extension SeededServer {
  /// Writes why on the server, once: a document page of its own (`page`, one per class), which no list reads; its
  /// first line is why.
  func markSeedChanged(_ why: String, page: String) async throws {
    guard try await seedChangedMark(page: page) == nil else { return }
    try await require([
      "type": "create-document", "title": "Seed changed", "body": why, "pageId": page,
    ])
  }

  /// Why the seed was changed, when a restore said so on the server in `page`; nil while it is the seed.
  func seedChangedMark(page: String) async throws -> String? {
    let held = try await workspace().workspace
    let pages = held["pages"] as? [[String: Any]] ?? []
    guard pages.contains(where: { $0["id"] as? String == page }) else { return nil }
    let written = try await lines(of: page)
    return written.first { !$0.words.isEmpty }?.words ?? "a restore did not land"
  }

  /// Sends `action` as a command on the workspace as the server has it now; throws unless it is applied.
  func require(_ action: [String: Any]) async throws {
    let (held, owner) = try await workspace()
    guard let revision = held["revision"] as? Int, let url = URL(string: "\(base)/api/v1/commands") else {
      throw RestoreFailed("no revision or address")
    }
    let body: [String: Any] = [
      "operationId": "ui-test-restore-\(UUID().uuidString.lowercased())",
      "expectedRevision": revision,
      "expectedOwner": owner,
      "action": action,
      "basis": ["baseRevision": revision, "ownRevisions": [Int](), "readsBeyond": false],
    ]
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "content-type")
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (data, _) = try await URLSession.shared.data(for: request)
    let reply = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    guard reply?["status"] as? String == "applied" else {
      throw RestoreFailed("\(action["type"] ?? "") not applied: \(String(decoding: data, as: UTF8.self))")
    }
  }

  /// Saves the page with `document` as `save` does, on the page as the server has it now; throws unless the server
  /// answers 200.
  func requireSave(pageId: String, document: String) async throws {
    let (workspace, owner) = try await workspace()
    guard let revision = workspace["revision"] as? Int, let url = URL(string: "\(base)/api/v1/saves") else {
      throw RestoreFailed("no revision or address")
    }
    let stored = try await self.document(of: pageId)
    let body = Self.saveBody(
      pageId: pageId, document: document, stored: stored, revision: revision, owner: owner)
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "content-type")
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (data, reply) = try await URLSession.shared.data(for: request)
    guard (reply as? HTTPURLResponse)?.statusCode == 200 else {
      throw RestoreFailed("the save of \(pageId) was refused: \(String(decoding: data, as: UTF8.self))")
    }
  }

  /// The body of a `save-editor` to `POST /api/v1/saves`: `document` for the page whose stored text is `stored`, on the
  /// workspace at `revision`, as `owner`.
  private static func saveBody(
    pageId: String, document: String, stored: String, revision: Int, owner: String
  ) -> [String: Any] {
    [
      "operationId": "ui-test-restore-\(UUID().uuidString.lowercased())",
      "expectedRevision": revision,
      "expectedOwner": owner,
      "action": [
        "type": "save-editor", "pageId": pageId, "expectedContent": contentKey(stored), "document": document,
      ],
    ]
  }

  /// Reads `holds` every 200 ms for up to `timeout` seconds; throws when it never held.
  func requireSoon(
    _ what: String, timeout: TimeInterval = 10, _ holds: @Sendable () async throws -> Bool
  ) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    repeat {
      if try await holds() { return }
      try await Task.sleep(nanoseconds: 200_000_000)
    } while Date() < deadline
    throw RestoreFailed("the server does not hold \(what) after \(timeout) s")
  }
}

/// The web's date words (`dates.ts`, `en-US`) for days counted from the seeded today, written with an `en_US_POSIX`
/// formatter in UTC, so the tests do not read them from the app's own code.
enum Words {
  private static func format(_ today: Date, adding days: Int, _ pattern: String) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = .gmt
    formatter.calendar = calendar
    formatter.dateFormat = pattern
    return formatter.string(from: calendar.date(byAdding: .day, value: days, to: today)!)
  }

  /// "Sat"
  static func weekday(_ today: Date, adding days: Int) -> String { format(today, adding: days, "EEE") }
  /// "Nov 19", with the year when it is not today's: "Nov 19, 2025".
  static func monthDay(_ today: Date, adding days: Int) -> String {
    format(today, adding: days, "yyyy") == format(today, adding: 0, "yyyy")
      ? format(today, adding: days, "MMM d") : format(today, adding: days, "MMM d, yyyy")
  }
  /// "Saturday", as a Calendar header names the day.
  static func fullWeekday(_ today: Date, adding days: Int) -> String { format(today, adding: days, "EEEE") }
  /// "Dec 5", never with the year: a Calendar header shows none, across New Year too (`monthDay` adds it).
  static func calendarMonthDay(_ today: Date, adding days: Int) -> String { format(today, adding: days, "MMM d") }
  /// "Mon 12/7"
  static func shortLabel(_ today: Date, adding days: Int) -> String { format(today, adding: days, "EEE M/d") }
  /// "Sat, Nov 28"
  static func longLabel(_ today: Date, adding days: Int) -> String { format(today, adding: days, "EEE, MMM d") }
  /// "Thu, Dec 10", with the year when it is not today's: "Wed, Nov 24, 2027" (the repeat editor's footer, `nextDayLabel`
  /// in `todo-repeat-view.ts`).
  static func nextDayLabel(_ today: Date, adding days: Int) -> String {
    format(today, adding: days, "yyyy") == format(today, adding: 0, "yyyy")
      ? format(today, adding: days, "EEE, MMM d") : format(today, adding: days, "EEE, MMM d, yyyy")
  }
  /// "2026-11-28"
  static func iso(_ today: Date, adding days: Int = 0) -> String { format(today, adding: days, "yyyy-MM-dd") }
  /// "Monday, November 30", as the system's calendar labels a day's button (`calendarDay`), never with the year.
  static func calendarDayLabel(_ today: Date, adding days: Int) -> String { format(today, adding: days, "EEEE, MMMM d") }

  /// The web's `anotherDayOptions` on today's page of a plan row, less `Tomorrow`, which today's row has of its own:
  /// `This weekend` from Monday to Thursday, `Next week`, never two for one day.
  static func anotherDay(_ today: Date) -> [(label: String, days: Int)] {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let weekday = calendar.component(.weekday, from: today) - 1  // 0 is Sunday, as in JavaScript
    let toSaturday = (6 - weekday + 7) % 7 == 0 ? 7 : (6 - weekday + 7) % 7
    let toMonday = (1 - weekday + 7) % 7 == 0 ? 7 : (1 - weekday + 7) % 7
    var options: [(label: String, days: Int)] = []
    if (1...4).contains(weekday) { options.append(("This weekend", toSaturday)) }
    if toMonday != 1 { options.append(("Next week", toMonday)) }
    return options
  }

  /// The days the draft's menus of days offer on today's page (the web's `moveDays(today, today)`), counted from
  /// today: `anotherDay`'s days, since every one is after today and none is tomorrow. Monday to Thursday the Saturday
  /// and the next Monday, Friday and Saturday the next Monday, Sunday none.
  static func moveDays(_ today: Date) -> [Int] {
    anotherDay(today).map(\.days)
  }
}
