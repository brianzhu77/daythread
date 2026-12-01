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
}
