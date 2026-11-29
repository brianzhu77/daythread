/// A link to one line (`LineTarget`, `page-refs.ts`).
public struct LineTarget: Hashable, Sendable {
  public let pageId: String
  public let lineId: String
  public let taskId: String?

  public init(pageId: String, lineId: String, taskId: String? = nil) {
    self.pageId = pageId
    self.lineId = lineId
    self.taskId = taskId
  }

  public struct Resolved: Hashable, Sendable {
    public enum State: Hashable, Sendable { case live, moved, trashed, lineNotFound, pageNotFound }
    public let state: State
    public let pageId: String
    public let blockId: String?
    /// The page's date when it is a day page.
    public let day: LocalDate?
    /// A live day page's line: what the app can open.
    public var opensADay: Bool { (state == .live || state == .moved) && day != nil && blockId != nil }

    init(state: State, pageId: String, blockId: String?, day: LocalDate?) {
      self.state = state
      self.pageId = pageId
      self.blockId = blockId
      self.day = day
    }
  }

  /// `resolveLine`, for any target: the to-do path as `target(ofEvent:)` (shared code); any other line is on its page,
  /// read from `workspace` (parsed), or wherever a page holds its id (each page parsed until one does). Used by the
  /// shared cases; the app's rows use `target(ofEvent:)`.
  ///
  /// It is not `resolveLine` exactly: the to-do path reads the index's rows, which are rows on LIVE pages only, while
  /// the web's `rowsOf` also counts rows on pages in Trash and on the day template. They differ for one input: a target
  /// `{pageId: P, lineId: x, taskId: k}` where `k`'s only row is on a page in Trash and `x` is an ordinary line of the
  /// live page `P` (the web: `trashed`, on the Trash page; here: `live`, on `P`). No events row can be such a target:
  /// a chip's own row is always a live row.
  public func resolve(in workspace: Workspace, index: TodoIndex) -> Resolved {
    let page = workspace.pages.first { $0.id.hasSameCodeUnits(as: pageId) }
    let blocks = page.map { Document.blocks($0.document).flatMap(\.flattened) }
    let node = blocks?.first { $0.id.hasSameCodeUnits(as: lineId) }
    // `taskOf`: the target's own to-do, else the one its line is a row of.
    let followed = taskId.flatMap { $0.isEmpty ? nil : $0 } ?? node.flatMap { $0.isTaskRow ? $0.props["taskId"]?.stringValue : nil }
    if let followed, let row = index.followedRow(of: followed, from: pageId) { return row }
    if let page, let node {
      return Resolved(
        state: Self.isTrashed(page) ? .trashed : .live, pageId: page.id, blockId: node.id, day: Self.day(of: page))
    }
    // Not where it was: cut and pasted, a line keeps its id, and only one page holds an id.
    if let moved = Self.holder(of: lineId, in: workspace) {
      return Resolved(
        state: Self.isTrashed(moved.page) ? .trashed : .moved, pageId: moved.page.id, blockId: moved.blockId,
        day: Self.day(of: moved.page))
    }
    guard let page else { return Resolved(state: .pageNotFound, pageId: pageId, blockId: nil, day: nil) }
    return Resolved(state: Self.isTrashed(page) ? .trashed : .lineNotFound, pageId: page.id, blockId: nil, day: Self.day(of: page))
  }

  /// `holderOf`: the first page not in Trash that holds the line, else the first in Trash that does.
  private static func holder(of lineId: String, in workspace: Workspace) -> (page: Page, blockId: String)? {
    var trashed: (page: Page, blockId: String)?
    for page in workspace.pages {
      guard
        let node = Document.blocks(page.document).lazy.flatMap(\.flattened).first(where: { $0.id.hasSameCodeUnits(as: lineId) })
      else { continue }
      if !isTrashed(page) { return (page, node.id) }
      if trashed == nil { trashed = (page, node.id) }
    }
    return trashed
  }

  /// `Boolean(page.trashedAt)`: an empty stamp is none.
  private static func isTrashed(_ page: Page) -> Bool { !(page.trashedAt?.isEmpty ?? true) }

  private static func day(of page: Page) -> LocalDate? { page.type == "daily" ? page.date : nil }
}

extension TodoIndex {
  /// A to-do's row as a link to a line of it goes (`resolveLine`'s to-do path): its row on its planned day while open,
  /// on the day it was finished once it is not (`doneOn`, else its planned day), else the first row, a day page's first,
  /// the newest day first, then the index's order. The index reads live pages only, so a row on a page in Trash is
  /// never chosen here. Nil for a to-do the index does not hold, or one with no row.
  func followedRow(of taskId: String, from pageId: String) -> LineTarget.Resolved? {
    guard !taskId.isEmpty, let task = task(taskId) else { return nil }
    let ordered = rows(of: taskId).enumerated().sorted { a, b in
      switch (a.element.day, b.element.day) {
      case (nil, nil): return a.offset < b.offset
      case (nil, _?): return false
      case (_?, nil): return true
      case (let x?, let y?): return x == y ? a.offset < b.offset : y < x
      }
    }.map(\.element)
    func onDay(_ day: String?) -> TaskRow? {
      guard let day, !day.isEmpty else { return nil }
      return ordered.first { $0.day?.value.hasSameCodeUnits(as: day) == true }
    }
    let wanted: String? =
      if task.status == .open {
        plannedOn(task.id)?.value
      } else {
        task.status == .done && !(task.raw["doneOn"]?.stringValue ?? "").isEmpty
          ? task.raw["doneOn"]?.stringValue : plannedOn(task.id)?.value
      }
    guard let chosen = onDay(wanted) ?? ordered.first else { return nil }
    return LineTarget.Resolved(
      state: chosen.pageId.hasSameCodeUnits(as: pageId) ? .live : .moved, pageId: chosen.pageId, blockId: chosen.blockId,
      day: chosen.day)
  }
}
