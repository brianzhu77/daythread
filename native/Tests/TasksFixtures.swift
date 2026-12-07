import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadUI

/// A Tasks world of its own on Thursday 2026-11-26, written as the server's JSON: today's page holds `pack` (`sun`
/// nested), `bank` (due today), `bins` (a weekly repeat) and `ferns` (set aside); yesterday's `read` and the done
/// `garage` with `boxes` nested; tomorrow's `flights` with `seats` nested; a document `errands` with `bike`, `paint`
/// (blocked by `buy`) and `buy`; and two to-dos with no row, `plants` (set aside, due Monday) and `passport` (starting
/// Sunday, due Tuesday). Every row is a plan row dated its page's day but the errands'. The ids are lower-case words,
/// so `localeCompare` and code units order them alike.
enum TasksFixtures {
  static let today = LocalDate("2026-11-26")!

  /// The workspace's to-dos, in its order: (id, title, the fields that differ from an open to-do's).
  private static let tasks: [(id: String, title: String, fields: JSONObject)] = [
    ("pack", "Pack the bag", [:]),
    ("sun", "Buy sunscreen", [:]),
    ("bank", "Call the bank", ["deadlineOn": .string("2026-11-26")]),
    ("bins", "Take out the bins", [:]),
    ("ferns", "Water the ferns", ["paused": .bool(true)]),
    ("read", "Read a chapter", [:]),
    ("garage", "Clean the garage", ["status": .string("done"), "doneOn": .string("2026-11-25")]),
    ("boxes", "Sort the boxes", [:]),
    ("flights", "Book the flights", [:]),
    ("seats", "Choose seats", [:]),
    ("bike", "Fix the bike", [:]),
    ("paint", "Paint the fence", [:]),
    ("buy", "Buy paint", [:]),
    ("plants", "Water the plants", ["paused": .bool(true), "deadlineOn": .string("2026-11-30")]),
    ("passport", "Renew the passport", ["attentionOn": .string("2026-11-29"), "deadlineOn": .string("2026-12-01")]),
  ]

  private static func title(_ id: String) -> String { tasks.first { $0.id == id }?.title ?? id }

  private static func row(_ taskId: String, on date: String?, children: [Block] = []) -> Block {
    var props: JSONObject = ["taskId": .string(taskId), "role": .string("plan")]
    if let date { props["planDate"] = .string(date) }
    let words: JSONValue = .array([
      .object(["type": .string("text"), "text": .string(title(taskId)), "styles": .object([:])])
    ])
    return Block(id: "row-\(taskId)", type: "task", props: props, content: words, children: children)
  }

  private static func day(_ date: String, _ rows: [Block]) -> JSONValue {
    .object([
      "id": .string("day:\(date)"), "type": .string("daily"), "date": .string(date), "title": .string(""),
      "document": .string(Document.write(rows)),
    ])
  }

  /// The world, each to-do's fields in `changing` laid over its own (`["bank": ["deadlineOn": …]]`). `grandchild`
  /// nests `cream` (`Buy sun cream`) under `sun` on today's page, a row at depth 2. `links` are the world's, in order:
  /// by default the one, `paint` blocked by `buy`.
  static func workspace(
    changing changes: [String: JSONObject] = [:], grandchild: Bool = false,
    links: [(blocked: String, blocker: String)] = [(blocked: "paint", blocker: "buy")]
  ) throws -> Workspace {
    let today = "2026-11-26"
    let sunChildren = grandchild ? [row("cream", on: today)] : []
    let pages: [JSONValue] = [
      day(
        today,
        [
          row("pack", on: today, children: [row("sun", on: today, children: sunChildren)]), row("bank", on: today),
          row("bins", on: today), row("ferns", on: today),
        ]),
      day("2026-11-25", [row("read", on: "2026-11-25"), row("garage", on: "2026-11-25", children: [row("boxes", on: "2026-11-25")])]),
      day("2026-11-27", [row("flights", on: "2026-11-27", children: [row("seats", on: "2026-11-27")])]),
      .object([
        "id": .string("errands"), "type": .string("document"), "title": .string("Errands"),
        "document": .string(Document.write([row("bike", on: nil), row("paint", on: nil), row("buy", on: nil)])),
      ]),
    ]
    var all = tasks
    if grandchild { all.insert(("cream", "Buy sun cream", [:]), at: 2) }
    let todos: [JSONValue] = all.map { entry in
      var object: JSONObject = [
        "id": .string(entry.id), "title": .string(entry.title), "status": .string("open"), "paused": .bool(false),
        "deadlineOn": .null, "attentionOn": .null, "createdOn": .string("2026-11-20"), "version": .number("1"),
      ]
      for key in entry.fields.keys { object[key] = entry.fields[key] }
      let change = changes[entry.id] ?? [:]
      for key in change.keys { object[key] = change[key] }
      return .object(object)
    }
    let world: JSONObject = [
      "revision": .number("1"), "timezone": .string("UTC"), "pages": .array(pages), "tasks": .array(todos),
      "todoRepeats": .array([
        .object([
          "id": .string("repeat-bins"), "taskId": .string("bins"), "every": .string("week"), "interval": .number("1"),
          "from": .string("schedule"), "slot": .string(today), "start": .string(today),
          "createdAt": .string("2026-11-20T09:00:00.000Z"),
        ])
      ]),
      "links": .array(
        links.map { link in
          .object([
            "blockedId": .string(link.blocked), "blockerId": .string(link.blocker),
            "createdAt": .string("2026-11-20T09:00:00.000Z"),
          ])
        }),
    ]
    return try #require(Workspace(.object(world)))
  }

  /// The world with more links (1e.3b's line): `bank` blocked by `flights` (its line on tomorrow's page), `bike` by
  /// `pack` (today's page) and `buy` (the errands document, no day to open), `paint` by `buy` as in the world.
  static func linkedWorkspace(changing changes: [String: JSONObject] = [:]) throws -> Workspace {
    try workspace(
      changing: changes,
      links: [
        (blocked: "bank", blocker: "flights"), (blocked: "bike", blocker: "pack"), (blocked: "bike", blocker: "buy"),
        (blocked: "paint", blocker: "buy"),
      ])
  }

  /// `TaskLists.of` on the world (or on `workspace`), on Thursday.
  static func lists(_ view: TaskLists.View, held: Set<String> = [], in workspace: Workspace? = nil) throws
    -> TaskLists
  {
    let world = try workspace ?? Self.workspace()
    return TaskLists.of(view, in: world, index: TodoIndex(world, ancestry: true), today: today, holding: held)
  }

  /// The to-do's first item in `lists`.
  static func item(_ taskId: String, in lists: TaskLists) throws -> TaskLists.ItemID {
    try #require(lists.rows(of: taskId).first, "no row of \(taskId)")
  }

  /// The to-do's first row in `lists`.
  static func listed(_ taskId: String, in lists: TaskLists) throws -> TaskLists.Row {
    try #require(lists.row(try item(taskId, in: lists)), "no row of \(taskId)")
  }
}

/// A list's whole content drawn, a screen at a time: a window taller than the screen draws nothing, and a row at
/// the largest text size is taller than the screen. The image's points are the content's: a cell's frame is where it
/// is drawn.
@MainActor
enum ListDrawing {
  static func image(of list: UICollectionView, scale: CGFloat = 1, clippingCells clip: Bool) -> UIImage {
    settle(list)
    let size = CGSize(width: list.bounds.width, height: list.contentSize.height)
    let lowest = list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    format.opaque = true
    let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
      var top: CGFloat = 0
      while top < size.height {
        list.contentOffset = CGPoint(x: 0, y: max(-list.adjustedContentInset.top, min(top, lowest)))
        list.layoutIfNeeded()
        for cell in list.visibleCells {
          cell.clipsToBounds = clip
          cell.contentView.clipsToBounds = clip
        }
        let shown = list.contentOffset.y
        _ = list.drawHierarchy(
          in: CGRect(x: 0, y: shown, width: list.bounds.width, height: list.bounds.height), afterScreenUpdates: true)
        top = shown + list.bounds.height
      }
    }
    list.contentOffset = CGPoint(x: 0, y: -list.adjustedContentInset.top)
    list.layoutIfNeeded()
    return image
  }

  /// Scrolls through the list until its rows are measured: until then their heights are estimates.
  private static func settle(_ list: UICollectionView) {
    var height: CGFloat = -1
    var rounds = 0
    while height != list.contentSize.height, rounds < 10 {
      height = list.contentSize.height
      var top: CGFloat = -list.adjustedContentInset.top
      while top < list.contentSize.height {
        list.contentOffset = CGPoint(x: 0, y: top)
        list.layoutIfNeeded()
        top += list.bounds.height / 2
      }
      rounds += 1
    }
    list.contentOffset = CGPoint(x: 0, y: -list.adjustedContentInset.top)
    list.layoutIfNeeded()
  }
}

/// An image's pixels, one per point, as RGBA bytes, read for ink: anything clearly darker than the light page.
struct Ink {
  let bytes: [UInt8]
  let width: Int
  let height: Int

  init(_ image: UIImage) throws {
    let cg = try #require(image.cgImage)
    width = cg.width
    height = cg.height
    var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
    try bytes.withUnsafeMutableBytes { buffer in
      let context = try #require(
        CGContext(
          data: buffer.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
          bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
      context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
    }
    self.bytes = bytes
  }

  /// The list drawn with every cell clipped to its bounds and not, which must be the same pixels (nothing of a cell
  /// lies outside it); the unclipped drawing. Not valid on a list with a safe-area inset: measured (1e.3b, Task 7),
  /// the two drawings differ inside the cells there.
  @MainActor
  static func ofEveryCellClippedOrNot(
    _ list: UICollectionView, sourceLocation: SourceLocation = #_sourceLocation
  ) throws -> Ink {
    let clipped = try Ink(ListDrawing.image(of: list, clippingCells: true))
    let free = try Ink(ListDrawing.image(of: list, clippingCells: false))
    #expect(clipped.bytes == free.bytes, "a cell draws outside itself", sourceLocation: sourceLocation)
    return free
  }

  /// Ink is a pixel whose luminance is under `darkerThan` (0 black, 1 white): the default reads the label and the
  /// secondary colours; the tertiary colour on a light page needs about 0.95.
  private func inked(_ x: Int, _ y: Int, darkerThan limit: Double) -> Bool {
    let i = (y * width + x) * 4
    let luminance = 0.2126 * Double(bytes[i]) + 0.7152 * Double(bytes[i + 1]) + 0.0722 * Double(bytes[i + 2])
    return luminance / 255 < limit
  }

  /// The rows among `rows` that hold ink in `columns`.
  func inkRows(columns: Range<Int>, rows: Range<Int>, darkerThan limit: Double = 0.75) -> [Int] {
    let xs = max(0, columns.lowerBound)..<min(width, max(columns.lowerBound, columns.upperBound))
    let ys = max(0, rows.lowerBound)..<min(height, max(rows.lowerBound, rows.upperBound))
    return ys.filter { y in xs.contains { inked($0, y, darkerThan: limit) } }
  }

  /// The runs of inked columns across `rows`, left to right.
  func inkColumns(rows: Range<Int>, darkerThan limit: Double = 0.75) -> [Range<Int>] {
    let ys = max(0, rows.lowerBound)..<min(height, max(rows.lowerBound, rows.upperBound))
    var runs: [Range<Int>] = []
    var start: Int?
    for x in 0..<width {
      let ink = ys.contains { inked(x, $0, darkerThan: limit) }
      if ink, start == nil { start = x }
      if !ink, let first = start {
        runs.append(first..<x)
        start = nil
      }
    }
    if let first = start { runs.append(first..<width) }
    return runs
  }
}

/// The Tasks screen in its navigation controller (large titles), in a phone-wide window (or `width` points wide), over
/// a harness of the Tasks world, its rows read and acted on through the list. Its notice never leaves on its own unless
/// `noticeSleep` is the test's; a hold of a tick runs out only when the test answers its sleep (`holds.release(_:)`).
/// `read`: how the screen works its lists out (nil: the screen's own reader). `holdSleep`: the hold's sleep, when not
/// `holds`'. `voiceOver`: whether the notice takes VoiceOver as running.
@MainActor
struct TasksScreen {
  let harness: Harness
  let window: UIWindow
  let navigation: UINavigationController
  let screen: TasksViewController
  let holds: Waits

  init(
    _ harness: Harness, width: CGFloat = 402, size: UIContentSizeCategory? = nil,
    noticeSleep: @escaping @Sendable (Duration) async throws -> Void = neverEnding,
    read: TasksViewController.Read? = nil,
    holdSleep: (@Sendable (Duration) async throws -> Void)? = nil, voiceOver: Bool = false
  ) throws {
    self.harness = harness
    let holds = Waits()
    self.holds = holds
    screen = TasksViewController(
      model: harness.model, noticeSleep: noticeSleep, voiceOverRunning: { voiceOver },
      holdSleep: holdSleep ?? { try await holds.wait($0) }, read: read ?? TasksViewController.readOffMain)
    window = try testWindow(width: width)
    navigation = UINavigationController(rootViewController: screen)
    navigation.navigationBar.prefersLargeTitles = true
    if let size { navigation.traitOverrides.preferredContentSizeCategory = size }
    window.rootViewController = navigation
    window.makeKeyAndVisible()
    drawn()
  }

  /// Thursday noon, 2026-11-26, the Tasks world's today.
  static func thursdayNoon() -> Clock {
    let clock = Clock()
    clock.date = Date(timeIntervalSince1970: 1_795_694_400)
    return clock
  }

  /// A model signed in as `one` over the Tasks world (or `world`), at `clock`'s time. The engine's waits never run
  /// out, so it sends only what a test's step makes it send. `starts`: false leaves the model not started, with no
  /// copy shown. `drafts` are in the store before the engine starts.
  static func harness(
    world: Workspace? = nil, clock: Clock = thursdayNoon(), drafts: [PageDraft] = [], relay: StateRelay? = nil,
    starts: Bool = true
  ) async throws -> Harness {
    try await Harness(
      copy: try world ?? TasksFixtures.workspace(), clock: clock, drafts: drafts, sleep: neverEnding, relay: relay,
      starts: starts)
  }

  func drawn() {
    screen.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
  }

  /// What the list shows once `view`'s lists are applied; none while another view's are.
  func items(_ view: TaskLists.View) -> [TaskLists.ItemID] {
    drawn()
    guard screen.list.lists?.view == view else { return [] }
    return screen.list.dataSource.snapshot().itemIdentifiers.compactMap {
      if case .row(let id) = $0 { id } else { nil }
    }
  }

  /// The to-do's first item in the lists applied (on `date`, in Upcoming).
  func item(_ taskId: String, on date: LocalDate? = nil) throws -> TaskLists.ItemID {
    let shown = try #require(screen.list.lists, "no lists applied")
    return try #require(
      shown.rows(of: taskId).first { date == nil || $0.date == date }, "no row of \(taskId)")
  }

  func look(_ taskId: String, on date: LocalDate? = nil) throws -> TaskRowLook {
    try #require(screen.list.look(of: try item(taskId, on: date)))
  }

  func swipeTitles(_ taskId: String) throws -> [String] {
    screen.list.swipe(of: try item(taskId))?.actions.compactMap(\.title) ?? []
  }

  /// The row's menu item titled `title` (the third group's too), chosen through `list.perform`, the one entry point
  /// every way in reaches.
  func choose(_ title: String, on taskId: String) throws {
    let itemID = try item(taskId)
    let shown = try #require(screen.list.lists)
    let drawnRow = try #require(shown.row(itemID))
    let rowMenu = shown.menu(of: drawnRow)
    let choice = try #require(rowMenu.groups.flatMap(\.items).first { $0.title == title }, "no \(title)")
    screen.list.perform(choice, on: itemID)
  }

  /// The screen off screen, as when another tab is shown: another controller over it in its navigation.
  func away() {
    navigation.pushViewController(UIViewController(), animated: false)
    window.layoutIfNeeded()
  }

  /// The screen shown again.
  func back() {
    navigation.popToRootViewController(animated: false)
    drawn()
  }

  /// The repeat editor presented over the screen, once presented (soon: UIKit presents it in a later turn), its model
  /// and its controller.
  func editor() async throws -> (model: RepeatEditorModel, controller: RepeatEditorController) {
    try await soon {
      guard let presented = screen.presentedViewController else { return false }
      return !presented.isBeingPresented && presented.viewIfLoaded?.window != nil
    }
    let navigation = try #require(screen.presentedViewController as? UINavigationController, "no editor presented")
    let controller = try #require(navigation.viewControllers.first as? RepeatEditorController)
    let model = try #require(screen.repeatEditor)
    #expect(controller.editor === model)
    return (model, controller)
  }

  var notice: Notice? { screen.screenNotice.notice.shown }

  /// The notice's `Undo`, tapped.
  func undo() throws {
    let undoButton = try #require(Self.button(in: screen.screenNotice.notice) { $0.configuration?.title == "Undo" })
    undoButton.sendActions(for: .primaryActionTriggered)
  }

  func close() {
    screen.presentedViewController?.dismiss(animated: false)
    window.isHidden = true
  }

  private static func button(in view: UIView, where matches: (UIButton) -> Bool) -> UIButton? {
    if let shown = view as? UIButton, matches(shown) { return shown }
    for subview in view.subviews {
      if let found = button(in: subview, where: matches) { return found }
    }
    return nil
  }
}
