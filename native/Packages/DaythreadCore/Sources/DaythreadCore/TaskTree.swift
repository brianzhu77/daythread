import Foundation

/// A list of to-dos in outline order (`asTaskTree`, `task-tree.ts:46-80`), for the lists outside the page.
public enum TaskTree {
  public struct Row: Hashable, Sendable {
    public let id: String
    public let depth: Int
    /// The nearest ancestor, only for a row with no listed ancestor at all (`parents[0]`).
    public let outsideParent: String?

    public init(id: String, depth: Int, outsideParent: String?) {
      self.id = id
      self.depth = depth
      self.outsideParent = outsideParent
    }
  }

  /// `ids` in outline order: a row's parent is its nearest ancestor that is listed; a loop of parents is broken at the
  /// row whose ancestry's `fromDay` is oldest (nil oldest; ties: the later in `ids`), as often as loops remain; then each
  /// row with no parent in `ids`' order, its children after it in `ids`' order, depth one more each level; then any row
  /// not yet placed at depth 0. A second occurrence of an id is left out. `index` was built with `ancestry`.
  ///
  /// Read from the index once per id, with no search of the workspace; placing uses a stack, so a chain of any depth is safe.
  public static func rows(of ids: [String], index: TodoIndex) -> [Row] {
    rows(of: ids, ancestry: index.ancestry(of:))
  }

  /// The same over any ancestry: the tests give loops a workspace cannot make (a loop of a day-less page against a dated one).
  static func rows(of ids: [String], ancestry ancestryOf: (String) -> TaskAncestry?) -> [Row] {
    var items: [String] = []
    var place: [CodeUnitKey: Int] = [:]
    for id in ids where place[CodeUnitKey(id)] == nil {
      place[CodeUnitKey(id)] = items.count
      items.append(id)
    }

    let ancestries = items.map(ancestryOf)
    var parentOf: [Int?] = ancestries.map { ancestry in
      ancestry?.parents.lazy.compactMap { place[CodeUnitKey($0)] }.first
    }
    breakLoops(&parentOf, ancestries: ancestries)

    var children = [[Int]](repeating: [], count: items.count)
    for (position, parent) in parentOf.enumerated() { if let parent { children[parent].append(position) } }

    var rows: [Row] = []
    var placed = [Bool](repeating: false, count: items.count)
    func placeRows(from root: Int, outsideParent: String?) {
      var pending = [(item: Int, depth: Int)]([(root, 0)])
      var outside = outsideParent
      while let (item, depth) = pending.popLast() {
        guard !placed[item] else { continue }
        placed[item] = true
        rows.append(Row(id: items[item], depth: depth, outsideParent: outside))
        outside = nil
        for child in children[item].reversed() { pending.append((child, depth + 1)) }
      }
    }
    for item in items.indices where parentOf[item] == nil {
      let parents = ancestries[item]?.parents ?? []
      let outside = parents.first.flatMap { place[CodeUnitKey($0)] == nil ? $0 : nil }
      placeRows(from: item, outsideParent: outside)
    }
    for item in items.indices { placeRows(from: item, outsideParent: nil) }
    return rows
  }

  /// A parent is one row, so each loop is the one cycle of its chain: finding it once from any of its rows and dropping
  /// the same row as the web's repeated passes do gives the same forest.
  private static func breakLoops(_ parentOf: inout [Int?], ancestries: [TaskAncestry?]) {
    // 0: not met, 1: on the walk in progress, 2: met and known to end without a loop.
    var state = [UInt8](repeating: 0, count: parentOf.count)
    for start in parentOf.indices where state[start] == 0 {
      var walk: [Int] = []
      var at: Int? = start
      while let current = at, state[current] == 0 {
        state[current] = 1
        walk.append(current)
        at = parentOf[current]
      }
      if let back = at, state[back] == 1, let from = walk.firstIndex(of: back) {
        // The oldest page's row; of equal pages the later in the list.
        let drop = walk[from...].reduce(back) { kept, next in
          let nextDay = ancestries[next]?.fromDay, keptDay = ancestries[kept]?.fromDay
          let older = nextDay.map { day in keptDay.map { day < $0 } ?? false } ?? (keptDay != nil)
          return older || (nextDay == keptDay && next > kept) ? next : kept
        }
        parentOf[drop] = nil
      }
      for visited in walk { state[visited] = 2 }
    }
  }
}
