import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadEditor
@testable import DaythreadUI

/// The day the fixtures' plan rows are planned on unless told otherwise: Thursday, as the screens' tests run.
private let today = LocalDate("2026-11-26")!

func line(_ id: String, _ words: String) -> String {
  #"{"id":"\#(id)","type":"paragraph","props":{},"content":[{"type":"text","text":"\#(words)","styles":{}}],"children":[]}"#
}

/// A to-do's row: a plan row on `planDate`, or a reference row with no plan day.
func row(_ id: String, _ taskId: String, _ words: String, reference: Bool = false, on planDate: LocalDate = today)
  -> String
{
  let props =
    reference
    ? #"{"taskId":"\#(taskId)","role":"reference","planDate":""}"#
    : #"{"taskId":"\#(taskId)","role":"plan","planDate":"\#(planDate.value)"}"#
  let content = words.isEmpty ? "[]" : #"[{"type":"text","text":"\#(words)","styles":{}}]"#
  return #"{"id":"\#(id)","type":"task","props":\#(props),"content":\#(content),"children":[]}"#
}

/// A `@date` chip, as an inline item of a line's content: the event `eventId` on `date`, at `time` (`10:30`), or all
/// day when `time` is empty.
func chip(_ eventId: String, on date: LocalDate, at time: String = "") -> String {
  #"{"type":"dateMention","props":{"eventId":"\#(eventId)","date":"\#(date.value)","time":"\#(time)"}}"#
}

func page(_ date: LocalDate, _ lines: [String]) -> JSONValue {
  .object([
    "id": .string("day:\(date.value)"), "type": .string("daily"), "date": .string(date.value), "title": .string(""),
    "document": .string("[\(lines.joined(separator: ","))]"),
  ])
}

/// `start` is the to-do's Start date (`attentionOn`); `paused`, set aside with Not today.
func task(
  _ id: String, _ title: String, status: String = "open", due: LocalDate? = nil, version: Int = 1,
  paused: Bool = false, start: LocalDate? = nil
) -> JSONValue {
  .object([
    "id": .string(id), "title": .string(title), "status": .string(status), "paused": .bool(paused),
    "version": .number(String(version)), "deadlineOn": due.map { .string($0.value) } ?? .null,
    "attentionOn": start.map { .string($0.value) } ?? .null,
  ])
}

/// The server's Undo slot for `operationId` at `revision`, as the workspace carries it.
func marker(_ operationId: String, _ revision: Int) -> JSONValue {
  .object(["operationId": .string(operationId), "revision": .number(String(revision))])
}

/// `taskId`'s repeat every `every` (`week`, `day`), slotted on the fixtures' today, as the server writes the record.
func repeatRecord(of taskId: String, every: String = "week") -> JSONValue {
  .object([
    "id": .string("repeat-\(taskId)"), "taskId": .string(taskId), "every": .string(every), "interval": .number("1"),
    "from": .string("schedule"), "slot": .string(today.value), "start": .string(today.value),
    "createdAt": .string("2026-11-20T09:00:00.000Z"),
  ])
}

/// Today's page of the row's sheets (1e.3c): `Water the plants`, `Paint the hall`, `Buy paint` and the line `Walk` (or
/// `walk`'s words).
func sheetsPage(walk: String = "Walk") -> JSONValue {
  page(
    today,
    [
      row("r1", "water", "Water the plants"), row("r2", "paint", "Paint the hall"), row("r3", "buy", "Buy paint"),
      line("b", walk),
    ])
}

/// The row's sheets' world (1e.3c) at `revision`: `sheetsPage(walk:)`, `water` repeating weekly (or `repeats`, the
/// world's whole list), `paint` blocked by `buy`, and a document `Errands`; `water`'s fields `waterFields` laid over its
/// own.
func sheetsWorld(
  revision: Int = 1, walk: String = "Walk", waterFields: JSONObject = [:], repeats: [JSONValue]? = nil
) throws -> Workspace {
  var water = try #require(task("water", "Water the plants").objectValue)
  for key in waterFields.keys { water[key] = waterFields[key] }
  let errands: JSONValue = .object([
    "id": .string("errands"), "type": .string("document"), "title": .string("Errands"), "document": .string("[]"),
  ])
  let base = try copy(
    revision: revision, pages: [sheetsPage(walk: walk), errands],
    tasks: [.object(water), task("paint", "Paint the hall"), task("buy", "Buy paint")])
  var object = try #require(base.json().objectValue)
  object["todoRepeats"] = .array(repeats ?? [repeatRecord(of: "water")])
  object["links"] = .array([
    .object([
      "blockedId": .string("paint"), "blockerId": .string("buy"), "createdAt": .string("2026-11-20T09:00:00.000Z"),
    ])
  ])
  return try #require(Workspace(.object(object)))
}

func copy(revision: Int = 1, pages: [JSONValue], tasks: [JSONValue], undo: JSONValue? = nil) throws
  -> Workspace
{
  var object: JSONObject = [
    "revision": .number(String(revision)), "timezone": .string("UTC"), "pages": .array(pages), "tasks": .array(tasks),
  ]
  if let undo { object["undo"] = undo }
  return try #require(Workspace(.object(object)))
}

/// From `from` to `revision`, writing `pages` and `tasks`; the slot is this command's when `undo` names it.
/// `todoRepeats`, when given, is the workspace's whole list of repeat records after the change (the server sends it
/// whole, never as upserts). `links`, when given, is the workspace's whole list of links after the change, `(blocked,
/// blocker)` in order (sent whole too).
func changes(
  from: Int, to revision: Int, pages: [JSONValue] = [], tasks: [JSONValue] = [], undo operationId: String? = nil,
  todoRepeats: [JSONValue]? = nil, links: [(blocked: String, blocker: String)]? = nil
) throws -> WorkspaceChanges {
  var object: JSONObject = [
    "from": .number(String(from)), "revision": .number(String(revision)), "timezone": .string("UTC"),
    "pages": .object(["upsert": .array(pages), "remove": .array([])]),
    "tasks": .object(["upsert": .array(tasks), "remove": .array([])]),
  ]
  object["undo"] = operationId.map { marker($0, revision) } ?? .null
  if let todoRepeats { object["todoRepeats"] = .array(todoRepeats) }
  if let links {
    object["links"] = .array(
      links.map { link in
        .object([
          "blockedId": .string(link.blocked), "blockerId": .string(link.blocker),
          "createdAt": .string("2026-11-20T09:00:00.000Z"),
        ])
      })
  }
  return try #require(WorkspaceChanges(.object(object)))
}

func applied(_ changes: WorkspaceChanges, receipt: JSONValue = .object(["message": .string("Done")]))
  -> TestServer.Reply
{
  .outcome(.applied(receipt: receipt, changes: changes, owner: "one"))
}

func savedAs(_ changes: WorkspaceChanges) -> TestServer.Reply {
  .saved(.applied(receipt: .object(["revision": .number(String(changes.revision))]), changes: changes, owner: "one"))
}

/// The words of a document's lines, in page order.
func words(of document: String?) -> [String] {
  guard let document else { return [] }
  let page = EditablePage(document: document, pageDate: nil)
  return page.textBlocks.compactMap { page.content(of: $0)?.plain }
}

/// How long `soon` and `eventually` wait: `patience` of the main actor's own time, a few milliseconds at a time.
///
/// A turn that took longer than `turn` is counted as `turn`: CI's simulator holds the main thread for 5 to 15 seconds
/// in the turn after a sheet is presented (10.8 seconds on 2026-11-29, in one turn of a ten-second wait, with what
/// was waited for arriving in the turn after), and that is not time the code under test had. `ceiling` by the clock
/// ends the wait whatever the turns were.
@MainActor
struct Patience {
  static let step: UInt64 = 5_000_000
  static let turn: Duration = .milliseconds(50)
  static let ceiling: Duration = .seconds(120)

  private let clock = ContinuousClock()
  private var left: Duration
  private var last: ContinuousClock.Instant
  private let end: ContinuousClock.Instant

  init(_ patience: Duration) {
    left = patience
    last = clock.now
    end = clock.now.advanced(by: Self.ceiling)
  }

  /// Waits one step; false, without waiting, once the patience is used up.
  mutating func waitATurn() async throws -> Bool {
    guard left > .zero, clock.now < end else { return false }
    try await Task.sleep(nanoseconds: Self.step)
    let now = clock.now
    left -= min(now - last, Self.turn)
    last = now
    return true
  }
}

/// Waits for `condition`; records an issue after ten seconds of the main actor's own time (`Patience`). The wait is
/// long because it is not what is measured: CI's machines are several times slower than this one.
@MainActor
func soon(
  within patience: Duration = .seconds(10), _ condition: () -> Bool,
  sourceLocation: SourceLocation = #_sourceLocation
) async throws {
  var patience = Patience(patience)
  while !condition() {
    guard try await patience.waitATurn() else {
      Issue.record("Timed out waiting", sourceLocation: sourceLocation)
      return
    }
  }
}

/// `soon` for an answer only an actor can give.
@MainActor
func eventually(
  within patience: Duration = .seconds(10), _ condition: () async -> Bool,
  sourceLocation: SourceLocation = #_sourceLocation
) async throws {
  var patience = Patience(patience)
  while !(await condition()) {
    guard try await patience.waitATurn() else {
      Issue.record("Timed out waiting", sourceLocation: sourceLocation)
      return
    }
  }
}

/// Lets the main run loop turn for a while, so the screen acts on whatever it was told; for asserting that something
/// did not happen.
@MainActor
func turns() async throws {
  try await Task.sleep(nanoseconds: 300_000_000)
}

/// The day screen in a phone-sized window (or `width` points wide), its rows read and acted on as he does: a swipe's
/// action, an item of the circle's menu, a tap on a button. Its notice never leaves on its own, so a test reads it at
/// leisure, unless `noticeSleep` is the test's; nor does a hold of suggestions run out, unless `holdSleep` is. `size`: the
/// reader's text size, when not the default. `sheetRead`: how the row's sheets are read (nil: the screen's own).
@MainActor
struct RowScreen {
  let window: UIWindow
  let screen: DayViewController

  init(
    _ model: AppModel, on day: LocalDate? = nil, width: CGFloat = 402, size: UIContentSizeCategory? = nil,
    noticeSleep: @escaping @Sendable (Duration) async throws -> Void = neverEnding,
    holdSleep: @escaping @Sendable (Duration) async throws -> Void = neverEnding,
    sheetRead: DayViewController.SheetRead? = nil
  ) throws {
    screen = DayViewController(
      model: model, noticeSleep: noticeSleep, holdSleep: holdSleep,
      sheetRead: sheetRead ?? DayViewController.readSheet)
    window = try testWindow(width: width)
    let navigation = UINavigationController(rootViewController: screen)
    if let size { navigation.traitOverrides.preferredContentSizeCategory = size }
    window.rootViewController = navigation
    window.makeKeyAndVisible()
    if let day { screen.open(day) }
    drawn()
  }

  func drawn() {
    screen.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
  }

  var editor: DocumentViewController {
    screen.children.compactMap { $0 as? DocumentViewController }.first!
  }

  var notice: Notice? { screen.notice.shown }

  /// The row's two sheets over the day page, and their reader.
  var sheets: RowSheets { screen.sheets }
  var sheetReader: OffMainReader<DayViewController.DaySheetAsked, DayViewController.DaySheetReading> {
    screen.sheetReader
  }

  /// What the strip above the page shows.
  var facts: DayFacts { screen.factsModel.facts }

  var factsModel: DayFactsModel { screen.factsModel }

  /// The strip's view, in the day's header.
  var factsView: UIView { screen.factsView }

  /// The rows' cells, top to bottom.
  private var cells: [UICollectionViewCell] {
    drawn()
    guard let list = screen.list else { return [] }
    return list.visibleCells.filter { !$0.isHidden }.sorted { $0.frame.minY < $1.frame.minY }
  }

  var lines: [UITextView] { cells.compactMap { Self.textView(in: $0) } }

  /// What each line shows, top to bottom.
  var words: [String] { lines.map(\.text) }

  func line(_ words: String) throws -> UITextView {
    try #require(lines.first { $0.text == words }, "no line reads \"\(words)\"")
  }

  func cell(_ words: String) throws -> UICollectionViewCell {
    try #require(cells.first { Self.textView(in: $0)?.text == words }, "no row reads \"\(words)\"")
  }

  /// Puts the caret at the end of the line that reads `words` and types `text` there, as the keyboard does.
  @discardableResult
  func type(_ text: String, atEndOf words: String) throws -> UITextView {
    let line = try line(words)
    #expect(line.becomeFirstResponder())
    line.selectedRange = NSRange(location: (line.text as NSString).length, length: 0)
    line.insertText(text)
    return line
  }

  /// The trailing swipe the list offers for the row, as the system asks for it.
  func swipe(_ words: String) throws -> UISwipeActionsConfiguration? {
    let list = try #require(screen.list)
    let indexPath = try #require(list.indexPath(for: try cell(words)))
    return editor.listConfiguration.trailingSwipeActionsConfigurationProvider?(indexPath)
  }

  func swipeTitles(_ words: String) throws -> [String] {
    try swipe(words)?.actions.compactMap(\.title) ?? []
  }

  /// Taps the swipe's action named `title` on the row.
  func swipe(_ words: String, _ title: String) throws {
    let action = try #require(try swipe(words)?.actions.first { $0.title == title }, "no swipe \(title) on \(words)")
    action.handler(action, UIView(), { _ in })
  }

  /// Picks the item `title` of the row's circle menu (a touch and hold on the circle).
  func menu(_ words: String, _ title: String) throws {
    let circle = try #require(Self.button(in: try cell(words)) { $0.accessibilityLabel == "Complete \(words)" })
    let items = (circle.menu?.children ?? []).flatMap { ($0 as? UIMenu)?.children ?? [$0] }
    let item = try #require(items.compactMap { $0 as? UIAction }.first { $0.title == title }, "no \(title)")
    item.performWithSender(nil, target: nil)
  }

  /// The titles of the row's circle menu, every group's in order; none when it has no menu.
  func menuTitles(_ words: String) throws -> [String] {
    let circle = try #require(Self.button(in: try cell(words)) { $0.accessibilityLabel == "Complete \(words)" })
    return (circle.menu?.children ?? []).flatMap { ($0 as? UIMenu)?.children ?? [$0] }.map(\.title)
  }

  func tick(_ words: String) throws {
    let circle = try #require(Self.button(in: try cell(words)) { $0.accessibilityLabel == "Complete \(words)" })
    circle.sendActions(for: .primaryActionTriggered)
  }

  /// The reference row's own `Plan for today` button.
  func planForToday(_ words: String) throws {
    let button = try #require(Self.button(in: try cell(words)) { $0.configuration?.title == "Plan for today" })
    button.sendActions(for: .primaryActionTriggered)
  }

  /// Chooses `title` in the action sheet showing: the sheet goes, then its action's handler runs, as the system does
  /// on a tap. The handler is read by key: UIKit gives a test no other way to run it.
  func choose(_ title: String) throws {
    typealias Handler = @convention(block) (UIAlertAction) -> Void
    let sheet = try #require(screen.presentedViewController as? UIAlertController, "no sheet")
    let action = try #require(sheet.actions.first { $0.title == title }, "no \(title)")
    let handler = try #require(action.value(forKey: "handler") as AnyObject?)
    sheet.dismiss(animated: false)
    unsafeBitCast(handler, to: Handler.self)(action)
  }

  /// The notice's `Undo`, tapped.
  func undo() throws {
    let button = try #require(Self.button(in: screen.notice) { $0.configuration?.title == "Undo" }, "no Undo")
    button.sendActions(for: .primaryActionTriggered)
  }

  /// The row's marks line, as the list draws it under the words.
  func marks(_ words: String) throws -> String? {
    (try cell(words).contentConfiguration as? UIListContentConfiguration)?.secondaryAttributedText?.string
  }

  /// Whether the row's words are drawn dimmed, as while its action is out.
  func dimmed(_ words: String) throws -> Bool {
    let line = try line(words)
    return line.attributedText.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == .tertiaryLabel
  }

  func close() {
    screen.presentedViewController?.dismiss(animated: false)
    window.endEditing(true)
    window.isHidden = true
  }

  private static func textView(in view: UIView) -> UITextView? {
    if let view = view as? UITextView { return view }
    return view.subviews.lazy.compactMap { textView(in: $0) }.first
  }

  private static func button(in view: UIView, where matches: (UIButton) -> Bool) -> UIButton? {
    if let button = view as? UIButton, matches(button) { return button }
    for subview in view.subviews {
      if let found = button(in: subview, where: matches) { return found }
    }
    return nil
  }
}
