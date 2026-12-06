import Testing

@testable import DaythreadCore

/// The ancestry a `TodoIndex` reads when asked, and nothing of it when not.
@Suite struct TodoIndexAncestryTests {
  private static func world(_ file: String, _ name: String) throws -> Workspace {
    let entry = try #require(try Fixtures.cases(file).first { $0["name"]?.stringValue == name })
    return try Fixtures.workspace(of: entry, name)
  }

  @Test func without_ancestry_nothing_is_recorded_and_the_answers_are_the_same() throws {
    let entries = try Fixtures.cases("tasks/tree.json") + Fixtures.cases("tasks/lists.json")
    #expect(entries.count == 24)  // tasks/lists.json gained the-third-group (slice 1e.3a, Task 1)
    for entry in entries {
      let name = entry["name"]?.stringValue ?? "?"
      let workspace = try Fixtures.workspace(of: entry, name)
      let plain = TodoIndex(workspace), asked = TodoIndex(workspace, ancestry: true)
      #expect(!plain.hasAncestry, "\(name)")
      #expect(asked.hasAncestry, "\(name)")
      for page in workspace.pages {
        #expect(plain.planRows(onPage: page.id).isEmpty, "plan rows: \(name)")
        if let day = page.date { #expect(plain.dayPageId(on: day) == nil, "day page: \(name)") }
      }
      for task in workspace.tasks {
        #expect(plain.ancestry(of: task.id) == nil, "ancestry: \(name)")
        #expect(plain.rows(of: task.id) == asked.rows(of: task.id), "rows: \(name)")
        #expect(plain.plannedOn(task.id) == asked.plannedOn(task.id), "plannedOn: \(name)")
        #expect(plain.repeatRule(of: task.id) == asked.repeatRule(of: task.id), "repeat: \(name)")
        #expect(plain.blockers(of: task.id) == asked.blockers(of: task.id), "blockers: \(name)")
      }
    }
  }

  @Test func a_template_row_is_an_ancestor_but_no_place() throws {
    let workspace = try Self.world("tasks/tree.json", "under-a-row-on-the-day-template")
    let index = TodoIndex(workspace, ancestry: true)
    #expect(index.ancestry(of: "editor-task:c")?.parents == ["editor-task:p"])
    #expect(index.ancestry(of: "editor-task:c")?.fromDay == nil)
    #expect(index.rows(of: "editor-task:p").isEmpty)
    #expect(index.plannedOn("editor-task:p") == nil)
    #expect(index.ancestry(of: "editor-task:p") == nil, "no to-do row above its own")
  }

  @Test func a_rows_template_is_marked_by_its_parent_not_its_page_id() throws {
    let workspace = try Self.world("tasks/tree.json", "under-a-row-on-a-rows-template")
    let template = try #require(workspace.pages.first { $0.type == "template" })
    #expect(template.id != "tpl-day")
    #expect(TodoIndex(workspace, ancestry: true).ancestry(of: "editor-task:c")?.parents == ["editor-task:p"])
  }

  @Test func a_template_in_trash_is_no_ancestor() throws {
    let nested = TestWorkspace.row("p", role: "reference", children: [TestWorkspace.row("c", role: "reference")])
    let workspace = try TestWorkspace.make(
      pages: [
        TestWorkspace.page(
          "tpl", type: "template", trashedAt: "2026-11-26T00:00:00.000Z", document: Document.write([nested]))
      ],
      tasks: [TestWorkspace.task("p"), TestWorkspace.task("c")])
    #expect(TodoIndex(workspace, ancestry: true).ancestry(of: "c") == nil)
  }

  @Test func plan_rows_are_in_document_order_every_row() throws {
    let workspace = try Self.world("tasks/lists.json", "today-in-document-order")
    let index = TodoIndex(workspace, ancestry: true)
    let today = try #require(LocalDate("2026-11-26"))
    let page = try #require(index.dayPageId(on: today))
    // The file's rows: the cancelled ones, the day's empty first row and a to-do met twice are all there.
    #expect(
      index.planRows(onPage: page) == [
        "c40b1475-b3d7-4369-b063-2549c388d7f7", "editor-task:day:2026-11-26:r0", "editor-task:pb",
        "editor-task:bs", "editor-task:cb", "editor-task:tb", "editor-task:blank1", "editor-task:blank2",
        "6b409779-f7d2-4798-aeff-4b19e9f3e250", "editor-task:pb", "98fd1254-0fe1-4767-ad1b-ec94e21a70fb",
      ])
  }

  @Test func plan_rows_leave_out_reference_rows_and_pages_that_are_not_live() throws {
    let workspace = try TestWorkspace.make(
      pages: [
        TestWorkspace.day("2026-11-26", rows: [TestWorkspace.row("a"), TestWorkspace.row("b", role: "reference")]),
        TestWorkspace.day("2026-11-27", rows: [TestWorkspace.row("c")], trashedAt: "2026-11-28T00:00:00.000Z"),
        TestWorkspace.page("tpl", type: "template", document: Document.write([TestWorkspace.row("d")])),
      ],
      tasks: ["a", "b", "c", "d"].map { TestWorkspace.task($0) })
    let index = TodoIndex(workspace, ancestry: true)
    #expect(index.planRows(onPage: "day:2026-11-26") == ["a"])
    #expect(index.planRows(onPage: "day:2026-11-27").isEmpty)
    #expect(index.planRows(onPage: "tpl").isEmpty)
    #expect(index.planRows(onPage: "nowhere").isEmpty)
  }

  @Test func the_day_page_is_the_webs() throws {
    let today = try #require(LocalDate("2026-11-26"))
    let stamped = try Self.world("tasks/lists.json", "today-page-with-an-empty-trash-stamp")
    #expect(TodoIndex(stamped, ancestry: true).dayPageId(on: today) == "day:2026-11-26")
    let trashed = try Self.world("tasks/lists.json", "today-page-in-trash")
    #expect(TodoIndex(trashed, ancestry: true).dayPageId(on: today) == nil)
  }

  @Test func the_day_page_of_a_date_is_the_first_live_one() throws {
    let workspace = try TestWorkspace.make(pages: [
      TestWorkspace.page("gone", type: "daily", date: "2026-11-26", trashedAt: "x", document: "[]"),
      TestWorkspace.page("first", type: "daily", date: "2026-11-26", document: "[]"),
      TestWorkspace.page("second", type: "daily", date: "2026-11-26", document: "[]"),
    ])
    #expect(TodoIndex(workspace, ancestry: true).dayPageId(on: try #require(LocalDate("2026-11-26"))) == "first")
  }

  @Test func a_row_nested_under_itself_keeps_the_webs_parents() throws {
    // The web drops a to-do from its own ancestors but keeps a repeated one of another to-do's.
    let workspace = try TestWorkspace.make(
      pages: [
        TestWorkspace.page(
          "doc",
          document: Document.write([
            TestWorkspace.row(
              "a", role: "reference",
              children: [
                TestWorkspace.row("a", role: "reference", children: [TestWorkspace.row("b", role: "reference")])
              ])
          ]))
      ],
      tasks: [TestWorkspace.task("a"), TestWorkspace.task("b")])
    let index = TodoIndex(workspace, ancestry: true)
    #expect(index.ancestry(of: "a") == nil)
    #expect(index.ancestry(of: "b")?.parents == ["a", "a"])
  }

  @Test func an_index_reused_lends_its_drafts_with_ancestry_too() throws {
    let workspace = try TestWorkspace.make(pages: [
      TestWorkspace.page(
        "draft:day:2026-11-26", type: "draft", parentId: "day:2026-11-26",
        document: #"{"status":"ready","items":[{"id":"i","anchor":"","state":"open"}],"moreOpen":[]}"#)
    ])
    let previous = TodoIndex(workspace)
    #expect(previous.draftsParsed == 1)
    #expect(TodoIndex(workspace, reusing: previous, ancestry: true).draftsParsed == 0)
  }
}
