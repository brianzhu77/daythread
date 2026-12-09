import DaythreadCore
import Testing

@testable import DaythreadEditor

/// Where a held line lands for a finger's height: the web's `dropAt` (`line-drag.ts:21-45`) over rows read from their
/// frames, each row its own line (its nested lines are rows of their own).
struct LandingTests {
  /// `a` (0), `a1` (1), `a2` (1), `a2x` (2), `b` (0), each 44 high from 0; `held` marks those ids held.
  private static func page(holding held: String?) -> LandingRows {
    let lines: [(id: String, depth: Int)] = [("a", 0), ("a1", 1), ("a2", 1), ("a2x", 2), ("b", 0)]
    return LandingRows(
      lines.enumerated().map { index, line in
        LandingRow(
          id: line.id, depth: line.depth, minY: Double(index) * 44, maxY: Double(index + 1) * 44,
          isHeld: line.id == held)
      })
  }

  private static func lands(_ id: String, _ place: MovePlace, _ lineY: Double, _ depth: Int) -> Landing {
    Landing(target: MoveTarget(id: id, place: place), lineY: lineY, depth: depth)
  }

  @Test(arguments: [
    (10.0, nil, lands("a", .before, 0, 0)),
    // The midline is not below.
    (22, nil, lands("a", .before, 0, 0)),
    // Below a parent: before its first child.
    (30, nil, lands("a1", .before, 44, 1)),
    (44, nil, lands("a1", .before, 44, 1)),
    (70, nil, lands("a1", .after, 88, 1)),
    (120, nil, lands("a2x", .before, 132, 2)),
    (170, nil, lands("a2x", .after, 176, 2)),
    (200, nil, lands("b", .after, 220, 0)),
    // Past the end.
    (500, nil, lands("b", .after, 220, 0)),
    // Above the first.
    (-20, nil, lands("a", .before, 0, 0)),
    // Over what is held.
    (100, "a2", nil),
    // Nested in what is held.
    (140, "a2", nil),
    // The first child held: after the parent's whole subtree.
    (30, "a1", lands("a", .after, 176, 0)),
    (120, "a2x", lands("a2", .after, 176, 1)),
  ] as [(Double, String?, Landing?)])
  func a_finger_lands_by_the_web_s_rule(y: Double, held: String?, expected: Landing?) {
    #expect(Self.page(holding: held).landing(atY: y) == expected)
  }

  /// Small pages, each line `(id, depth, height)` stacked from 0, for the ends of a page.
  private static let pages: [String: [(id: String, depth: Int, height: Double)]] = [
    // `b1` nested under `b`, last.
    "b1 last": [("a", 0, 44), ("b", 0, 44), ("b1", 1, 44)],
    // `b1x` nested two deep, last.
    "b1x last": [("a", 0, 44), ("b", 0, 44), ("b1", 1, 44), ("b1x", 2, 44)],
    "single": [("only", 0, 44)],
    // `z` has no height, between `a` and `b`.
    "zero height": [("a", 0, 44), ("z", 0, 0), ("b", 0, 44)],
  ]

  private static func page(_ name: String, holding held: String?) -> LandingRows {
    var top = 0.0
    var rows: [LandingRow] = []
    for line in pages[name] ?? [] {
      rows.append(
        LandingRow(id: line.id, depth: line.depth, minY: top, maxY: top + line.height, isHeld: line.id == held))
      top += line.height
    }
    return LandingRows(rows)
  }

  /// Below the end the web falls back to the last top-level block (`line-drag.ts:27-30`) and finds no nested line at
  /// the finger's height (`:32-36`), so the finger is below that block's own line.
  @Test(arguments: [
    // Below the last top-level block, whose first nested line is not held: before that line.
    ("b1 last", 200.0, nil, lands("b1", .before, 88, 1)),
    // Its first nested line held: after the block's whole subtree, at its depth.
    ("b1 last", 200, "b1", lands("b", .after, 132, 0)),
    // The block itself held: nowhere.
    ("b1 last", 200, "b", nil),
    ("b1x last", 500, nil, lands("b1", .before, 88, 1)),
    ("b1x last", 500, "b1", lands("b", .after, 176, 0)),
    ("b1x last", 500, "b1x", lands("b1", .before, 88, 1)),
    ("single", 10, nil, lands("only", .before, 0, 0)),
    ("single", 30, nil, lands("only", .after, 44, 0)),
    ("single", 500, nil, lands("only", .after, 44, 0)),
    // A row of no height is never the first whose bottom is below the finger.
    ("zero height", 44, nil, lands("b", .before, 44, 0)),
    ("zero height", 40, nil, lands("a", .after, 44, 0)),
  ] as [(String, Double, String?, Landing?)])
  func at_the_ends_of_a_page(page name: String, y: Double, held: String?, expected: Landing?) {
    #expect(Self.page(name, holding: held).landing(atY: y) == expected)
  }

  @Test func no_rows_no_landing() {
    #expect(LandingRows([]).landing(atY: 10) == nil)
    #expect(LandingRows([]).count == 0)
  }
}
