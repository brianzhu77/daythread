import DaythreadCore
import Foundation
import Testing
import UIKit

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
  /// nests `cream` (`Buy sun cream`) under `sun` on today's page, a row at depth 2.
  static func workspace(changing changes: [String: JSONObject] = [:], grandchild: Bool = false) throws -> Workspace {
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
      "links": .array([
        .object([
          "blockedId": .string("paint"), "blockerId": .string("buy"), "createdAt": .string("2026-11-20T09:00:00.000Z"),
        ])
      ]),
    ]
    return try #require(Workspace(.object(world)))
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
