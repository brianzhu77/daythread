import Testing

@testable import DaythreadCore

/// The Tasks screen's outline (`asTaskTree`, `task-tree.ts`), against the web's cases in `tasks/tree.json`.
@Suite struct TaskTreeTests {
  private static func described(_ rows: [TaskTree.Row]) -> [String] {
    rows.map { "\($0.id) depth \($0.depth) outside \($0.outsideParent ?? "-")" }
  }

  private static func ids(_ value: JSONValue?) -> [String] { (value?.arrayValue ?? []).compactMap(\.stringValue) }

  private static func treeCase(_ name: String) throws -> (workspace: Workspace, entry: JSONObject) {
    let entry = try #require(try Fixtures.cases("tasks/tree.json").first { $0["name"]?.stringValue == name })
    return (try Fixtures.workspace(of: entry, name), entry)
  }

  /// The to-do id of the row above the first row of `taskId` on the page; nil when it has none.
  private static func parent(of taskId: String, in document: String) -> String? {
    func find(_ blocks: [Block], above: String?) -> (found: Bool, parent: String?) {
      for block in blocks {
        let own = block.type == "task" ? block.props["taskId"]?.stringValue : nil
        if own == taskId { return (true, above) }
        let inner = find(block.children, above: own ?? above)
        if inner.found { return inner }
      }
      return (false, nil)
    }
    return find(Document.blocks(document), above: nil).parent
  }

  @Test func the_outline_is_the_webs() throws {
    let cases = try Fixtures.cases("tasks/tree.json")
    #expect(cases.count == 11)
    for entry in cases {
      let name = entry["name"]?.stringValue ?? "?"
      let workspace = try Fixtures.workspace(of: entry, name)
      let wanted = (entry["rows"]?.arrayValue ?? []).compactMap(\.objectValue).map { row in
        "\(row["id"]?.stringValue ?? "?") depth \(row["depth"]?.intValue ?? -1) outside "
          + (row["outsideParent"]?.stringValue ?? "-")
      }
      let rows = TaskTree.rows(of: Self.ids(entry["ids"]), index: TodoIndex(workspace, ancestry: true))
      #expect(Self.described(rows) == wanted, "\(name)")
    }
  }

  @Test func of_two_day_pages_of_one_date_the_ancestry_is_the_webs() throws {
    let (workspace, entry) = try Self.treeCase("two-day-pages-of-one-date")
    let chosen = try #require(entry["chosen"]?.stringValue)
    let page = try #require(workspace.pages.first { $0.id == chosen })
    let wantedParent = try #require(Self.parent(of: "editor-task:c", in: page.document))
    let ancestry = try #require(TodoIndex(workspace, ancestry: true).ancestry(of: "editor-task:c"))
    #expect(ancestry.parents.first == wantedParent)
    #expect(ancestry.fromDay == LocalDate("2026-11-24"))
  }

  @Test func of_three_day_pages_of_one_date_the_last_is_chosen() throws {
    let date = "2026-11-24"
    func page(_ id: String, parent: String) -> JSONValue {
      let nested = TestWorkspace.row("c", role: "reference")
      return TestWorkspace.page(
        id, type: "daily", date: date,
        document: Document.write([TestWorkspace.row(parent, children: [nested])]))
    }
    let workspace = try TestWorkspace.make(
      pages: [page("day:a", parent: "p1"), page("day:b", parent: "p2"), page("day:c", parent: "p3")],
      tasks: ["p1", "p2", "p3", "c"].map { TestWorkspace.task($0) })
    #expect(TodoIndex(workspace, ancestry: true).ancestry(of: "c")?.parents == ["p3"])
  }

  @Test func a_second_occurrence_of_an_id_is_left_out() throws {
    let (workspace, _) = try Self.treeCase("parent-and-child-listed")
    let p = "editor-task:p", c = "editor-task:c"
    let rows = TaskTree.rows(of: [p, c, p], index: TodoIndex(workspace, ancestry: true))
    #expect(Self.described(rows) == ["\(p) depth 0 outside -", "\(c) depth 1 outside -"])
  }

  @Test func a_chain_of_ten_thousand_parents_is_placed_without_recursion() throws {
    // To-do n sits under to-do n-1 on a page of its own, so no document is deep and the outline is.
    let count = 10_000
    let pages = (1..<count).map { n in
      TestWorkspace.page(
        "page:\(n)",
        document: Document.write([
          TestWorkspace.row("t\(n - 1)", role: "reference", children: [TestWorkspace.row("t\(n)", role: "reference")])
        ]))
    }
    let ids = (0..<count).map { "t\($0)" }
    let workspace = try TestWorkspace.make(pages: pages, tasks: ids.map { TestWorkspace.task($0) })
    let rows = TaskTree.rows(of: ids.reversed(), index: TodoIndex(workspace, ancestry: true))
    #expect(rows.map(\.id) == ids)
    #expect(rows.map(\.depth) == Array(0..<count))
  }

  // MARK: Loops
  //
  // Each expected value below was worked out by hand from `asTaskTree` (src/domain/task-tree.ts): a row's parent is the
  // first of its ancestry's parents that is listed; for each row in `items` order the chain of parents is followed until
  // an id repeats, the loop is the chain from the repeated id on, and `reduce` keeps `a` unless `from(b) < from(a)` or
  // (equal and `order(b) > order(a)`), where `from` is `''` for no day and `order` is the place in the list. That row's
  // parent is cleared, the passes repeat until no loop remains, then rows with no parent are placed in list order, each
  // followed by its children in list order. A loop is all dated or all day-less, never mixed: a row's chosen page holds
  // its parent, and a day page for the child gives the parent a day-page holder too. Equal days do occur in a workspace:
  // in a loop of three (see the last test), and in a two-loop when two day pages share a date and one row is planned
  // there while the other has only reference rows there. These tests give the ancestries themselves, to reach the
  // day-less case and the shapes a workspace makes awkward; the last one is a real workspace.

  private static func outline(_ ids: [String], _ ancestries: [String: (parents: [String], day: String?)]) -> [String] {
    let rows = TaskTree.rows(of: ids) { id in
      ancestries[id].map { TaskAncestry(parents: $0.parents, fromDay: $0.day.flatMap(LocalDate.init)) }
    }
    return rows.map { "\($0.id)/\($0.depth)/\($0.outsideParent ?? "-")" }
  }

  @Test func of_a_loop_of_equal_days_the_later_in_the_list_is_dropped() {
    // A over B, B over A, both 11-24. [A, B]: one loop [A, B]; reduce(a = A): b = B is equal and 1 > 0, so B drops.
    // B is the root, A its child: B/0, A/1. [B, A]: b = A is equal and 1 > 0, so A drops: A/0, B/1.
    let both = ["a": (parents: ["b"], day: "2026-11-24"), "b": (parents: ["a"], day: "2026-11-24")] as [String: (parents: [String], day: String?)]
    #expect(Self.outline(["a", "b"], both) == ["b/0/-", "a/1/-"])
    #expect(Self.outline(["b", "a"], both) == ["a/0/-", "b/1/-"])
  }

  @Test func of_a_loop_the_row_with_no_day_is_the_oldest() {
    // A has no day (`''`), B 11-24. [A, B]: reduce(a = A): b = B, '2026-11-24' < '' is false, not equal: A stays, drops.
    // [B, A]: loop [B, A]; reduce(a = B): b = A, '' < '2026-11-24': A drops. Either way A is the root: A/0, B/1.
    let mixed = ["a": (parents: ["b"], day: nil), "b": (parents: ["a"], day: "2026-11-24")] as [String: (parents: [String], day: String?)]
    #expect(Self.outline(["a", "b"], mixed) == ["a/0/-", "b/1/-"])
    #expect(Self.outline(["b", "a"], mixed) == ["a/0/-", "b/1/-"])
  }

  @Test func two_separate_loops_are_each_broken() {
    // A/B: A 11-24, B 11-25: A drops. C/D: C 11-27, D 11-26: D drops. Roots in list order: A (B is its child), then D (C
    // is its child): A/0, B/1, D/0, C/1.
    let two = [
      "a": (parents: ["b"], day: "2026-11-24"), "b": (parents: ["a"], day: "2026-11-25"),
      "c": (parents: ["d"], day: "2026-11-27"), "d": (parents: ["c"], day: "2026-11-26"),
    ] as [String: (parents: [String], day: String?)]
    #expect(Self.outline(["a", "b", "c", "d"], two) == ["a/0/-", "b/1/-", "d/0/-", "c/1/-"])
  }

  @Test func a_tail_into_a_loop_hangs_from_the_row_the_loop_is_broken_at() {
    // X over A, A over B, B over A; A 11-24, B 11-25, X 11-26. [X, A, B]: the chain from X is X, A, B, then A repeats:
    // the loop is [A, B], A is older and drops. Roots: A only; its children in list order: X, then B: A/0, X/1, B/1.
    let tail = [
      "x": (parents: ["a"], day: "2026-11-26"), "a": (parents: ["b"], day: "2026-11-24"),
      "b": (parents: ["a"], day: "2026-11-25"),
    ] as [String: (parents: [String], day: String?)]
    #expect(Self.outline(["x", "a", "b"], tail) == ["a/0/-", "x/1/-", "b/1/-"])
  }

  @Test func a_row_whose_nearest_parent_is_unlisted_hangs_from_its_listed_ancestor_in_a_loop() {
    // Y's parents are [Z, A], Z unlisted: its parent is A. The rest is the tail's: A drops, Y and B hang from A, and Y,
    // which has a listed parent, has no outside parent: A/0, Y/1, B/1. Without A and B in the list Y is a root and its
    // outside parent is parents[0], Z.
    let skipped = [
      "y": (parents: ["z", "a"], day: "2026-11-26"), "a": (parents: ["b"], day: "2026-11-24"),
      "b": (parents: ["a"], day: "2026-11-25"),
    ] as [String: (parents: [String], day: String?)]
    #expect(Self.outline(["y", "a", "b"], skipped) == ["a/0/-", "y/1/-", "b/1/-"])
    #expect(Self.outline(["y"], skipped) == ["y/0/z"])
  }

  @Test func in_a_real_loop_of_three_with_two_rows_of_one_day_the_later_in_the_list_is_dropped() throws {
    // Page D (11-24) holds c over b over a: b has [c] and a has [b, c] above it there. Page E (11-26) holds a over c: c
    // has [a]. Plan rows: a and b on D only, c on E only, so a's and b's chosen page is D (planned 11-24, and E is dated
    // otherwise) and c's is E: a and b have the day 11-24, c 11-26. Nearest listed parents: a over b, b over c, c over a.
    // `asTaskTree` over [a, b, c]: the chain from a is a, b, c, then a repeats; the loop is [a, b, c]; reduce(a = a):
    // b is equal with order 1 > 0, so b; c: '2026-11-26' < '2026-11-24' is false and not equal, so b. b drops.
    // Roots: b, whose children are a (a's parent is b), whose child is c: b/0, a/1, c/2. With the tie flipped a drops:
    // a/0, c/1, b/2.
    let pageD = TestWorkspace.day(
      "2026-11-24",
      rows: [
        TestWorkspace.row(
          "c", role: "reference", children: [TestWorkspace.row("b", children: [TestWorkspace.row("a")])])
      ])
    let pageE = TestWorkspace.day(
      "2026-11-26", rows: [TestWorkspace.row("a", role: "reference", children: [TestWorkspace.row("c")])])
    let workspace = try TestWorkspace.make(
      pages: [pageD, pageE], tasks: ["a", "b", "c"].map { TestWorkspace.task($0) })
    let index = TodoIndex(workspace, ancestry: true)
    #expect(index.ancestry(of: "a")?.fromDay == LocalDate("2026-11-24"))
    #expect(index.ancestry(of: "b")?.fromDay == LocalDate("2026-11-24"))
    #expect(index.ancestry(of: "c")?.fromDay == LocalDate("2026-11-26"))
    #expect(
      Self.described(TaskTree.rows(of: ["a", "b", "c"], index: index)) == [
        "b depth 0 outside -", "a depth 1 outside -", "c depth 2 outside -",
      ])
  }
}
