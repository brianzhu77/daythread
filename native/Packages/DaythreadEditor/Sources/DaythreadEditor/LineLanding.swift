import DaythreadCore
import Foundation

/// One listed line row as the landing reads it: its id, depth, its frame's top and bottom in the list's content
/// coordinates, and whether it is one of the held blocks (not their nested rows).
struct LandingRow: Equatable, Sendable {
  let id: String
  let depth: Int
  let minY: Double
  let maxY: Double
  let isHeld: Bool
}

/// Where a drop lands, and where its line is drawn: the target, the line's y and its depth.
struct Landing: Equatable, Sendable {
  let target: MoveTarget
  let lineY: Double
  let depth: Int
}

/// The rows in list order, with each row's parent and the last row of its subtree worked out once (O(n)).
///
/// The web's `dropAt` reads the DOM, where a block's box holds its nested blocks; here each row is its own line only,
/// so the nesting the DOM gives is rebuilt from the rows' depths.
struct LandingRows: Sendable {
  /// The rows as read, in list order.
  let rows: [LandingRow]
  /// Each row's parent's index; nil at the top level.
  private let parents: [Int?]
  /// The index of the last row nested, at any depth, under each row; its own index when it has none.
  private let subtreeEnds: [Int]

  init(_ rows: [LandingRow]) {
    self.rows = rows
    var parents = [Int?](repeating: nil, count: rows.count)
    var open: [Int] = []
    for (index, row) in rows.enumerated() {
      while let last = open.last, rows[last].depth >= row.depth { open.removeLast() }
      parents[index] = open.last
      open.append(index)
    }
    // A row's subtree ends where its last nested row's does; walked from the end, each row's end is final before its
    // parent reads it.
    var ends = Array(rows.indices)
    for index in rows.indices.reversed() {
      if let parent = parents[index] { ends[parent] = max(ends[parent], ends[index]) }
    }
    self.parents = parents
    subtreeEnds = ends
  }

  var count: Int { rows.count }

  /// `dropAt` over the rows (`line-drag.ts:21-45`).
  func landing(atY y: Double) -> Landing? {
    guard !rows.isEmpty else { return nil }
    // The first row whose bottom is below the finger, by halves. Past the end the web takes the last top-level block
    // (`line-drag.ts:27-30`) and finds no line nested in it at the finger's height (`:32-36`): the last row's
    // top-level ancestor, the finger below its own line.
    var low = 0
    var high = rows.count
    while low < high {
      let middle = (low + high) / 2
      if rows[middle].maxY > y { high = middle } else { low = middle + 1 }
    }
    var index = low
    if index == rows.count {
      index = rows.count - 1
      while let parent = parents[index] { index = parent }
    }
    var ancestor: Int? = index
    while let at = ancestor {
      if rows[at].isHeld { return nil }
      ancestor = parents[at]
    }
    let row = rows[index]
    let below = y > (row.minY + row.maxY) / 2
    // Below a line with lines nested under it is above the first of those, unless that one is held.
    let next = index + 1
    if below, next < rows.count, parents[next] == index, !rows[next].isHeld {
      let child = rows[next]
      return Landing(target: MoveTarget(id: child.id, place: .before), lineY: child.minY, depth: child.depth)
    }
    if below {
      let end = rows[subtreeEnds[index]]
      return Landing(target: MoveTarget(id: row.id, place: .after), lineY: end.maxY, depth: row.depth)
    }
    return Landing(target: MoveTarget(id: row.id, place: .before), lineY: row.minY, depth: row.depth)
  }
}
