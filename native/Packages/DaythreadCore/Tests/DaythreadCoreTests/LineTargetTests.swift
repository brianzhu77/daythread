import Testing

@testable import DaythreadCore

/// Where a link to one line goes now (`resolveLine`, `page-refs.ts`), and an event's line resolved from the index.
@Suite struct LineTargetTests {
  static func state(_ word: String?) throws -> LineTarget.Resolved.State {
    switch try #require(word) {
    case "live": .live
    case "moved": .moved
    case "trashed": .trashed
    case "line-not-found": .lineNotFound
    case "page-not-found": .pageNotFound
    default: throw Fixtures.Missing(path: "state: \(word ?? "")")
    }
  }

  /// What a case file says a resolve is.
  static func resolved(_ object: JSONObject?) throws -> LineTarget.Resolved {
    let object = try #require(object)
    return LineTarget.Resolved(
      state: try state(object["state"]?.stringValue), pageId: try #require(object["pageId"]?.stringValue),
      blockId: object["blockId"]?.stringValue, day: object["day"]?.stringValue.flatMap(LocalDate.init))
  }

  @Test func targets_are_the_webs() throws {
    let cases = try Fixtures.cases("events/targets.json")
    #expect(!cases.isEmpty)
    for entry in cases {
      let name = entry["name"]?.stringValue ?? "?"
      let workspace = try Fixtures.workspace(of: entry, name)
      let target = try #require(entry["target"]?.objectValue, "target: \(name)")
      let line = LineTarget(
        pageId: try #require(target["pageId"]?.stringValue), lineId: try #require(target["lineId"]?.stringValue),
        taskId: target["taskId"]?.stringValue)
      let wanted = try Self.resolved(entry["resolved"]?.objectValue)
      #expect(line.resolve(in: workspace, index: TodoIndex(workspace)) == wanted, "\(name)")
    }
  }

  private static func referenceRow(_ id: String, _ taskId: String) -> Block {
    Block(id: id, type: "task", props: ["taskId": .string(taskId), "role": .string("reference")])
  }

  @Test func rows_of_a_to_do_are_taken_in_the_webs_order() throws {
    // Stored as a document page, then an older and a newer day page; the to-do is planned on a day with no row.
    let doc = TestWorkspace.page("doc-a", document: Document.write([Self.referenceRow("a1", "k1")]))
    let older = TestWorkspace.day("2026-11-20", rows: [Self.referenceRow("b1", "k1")])
    let newer = TestWorkspace.day("2026-11-24", rows: [Self.referenceRow("c1", "k1")])
    let workspace = try TestWorkspace.make(pages: [doc, older, newer], tasks: [TestWorkspace.task("k1")])
    let index = TodoIndex(workspace)
    #expect(index.rows(of: "k1").map(\.pageId) == ["doc-a", "day:2026-11-20", "day:2026-11-24"])
    let resolved = LineTarget(pageId: "doc-a", lineId: "a1", taskId: "k1").resolve(in: workspace, index: index)
    #expect(resolved.state == .moved)
    #expect(resolved.pageId == "day:2026-11-24")
    #expect(resolved.blockId == "c1")
    #expect(resolved.day == LocalDate("2026-11-24"))
  }

  @Test func an_open_to_do_goes_to_the_row_on_its_planned_day() throws {
    let plan = Block(id: "p1", type: "task", props: ["taskId": .string("k1"), "role": .string("plan")])
    let workspace = try TestWorkspace.make(
      pages: [
        TestWorkspace.day("2026-11-26", rows: [Self.referenceRow("f1", "k1")]),
        TestWorkspace.day("2026-11-24", rows: [plan]),
        TestWorkspace.day("2026-11-27", rows: [Self.referenceRow("f2", "k1")]),
      ], tasks: [TestWorkspace.task("k1")])
    let resolved = LineTarget(pageId: "day:2026-11-26", lineId: "f1").resolve(in: workspace, index: TodoIndex(workspace))
    #expect(resolved.state == .moved)
    #expect(resolved.pageId == "day:2026-11-24")
    #expect(resolved.blockId == "p1")
  }

  @Test func two_rows_on_one_page_keep_document_order() throws {
    let rows = [
      Self.referenceRow("f1", "k1"), Block(id: "between", type: "bulletListItem"), Self.referenceRow("f2", "k1"),
    ]
    let workspace = try TestWorkspace.make(
      pages: [TestWorkspace.day("2026-11-26", rows: rows)], tasks: [TestWorkspace.task("k1")])
    let resolved = LineTarget(pageId: "day:2026-11-26", lineId: "f2").resolve(in: workspace, index: TodoIndex(workspace))
    #expect(resolved.state == .live)
    #expect(resolved.blockId == "f1")
  }

  @Test func two_day_pages_of_one_date_keep_the_stored_order() throws {
    let first = TestWorkspace.page(
      "day:first", type: "daily", date: "2026-11-24", document: Document.write([Self.referenceRow("f1", "k1")]))
    let second = TestWorkspace.page(
      "day:second", type: "daily", date: "2026-11-24", document: Document.write([Self.referenceRow("f2", "k1")]))
    let elsewhere = TestWorkspace.page("doc-a", document: Document.write([Self.referenceRow("a1", "k1")]))
    let workspace = try TestWorkspace.make(pages: [elsewhere, first, second], tasks: [TestWorkspace.task("k1")])
    let resolved = LineTarget(pageId: "doc-a", lineId: "a1").resolve(in: workspace, index: TodoIndex(workspace))
    #expect(resolved.pageId == "day:first")
    #expect(resolved.blockId == "f1")
  }

  @Test func an_events_target_is_the_general_resolves() throws {
    let file = try Fixtures.object("events/rows.json")
    let cases = try #require(file["cases"]?.arrayValue).compactMap(\.objectValue)
    #expect(!cases.isEmpty)
    var checked = 0
    for entry in cases {
      let name = entry["name"]?.stringValue ?? "?"
      let workspace = try Fixtures.workspace(of: entry, name)
      let index = TodoIndex(workspace)
      for row in entry["rows"]?.arrayValue?.compactMap(\.objectValue) ?? [] {
        let id = try #require(row["eventId"]?.stringValue)
        let event = try #require(index.event(id), "\(name): \(id)")
        let general = LineTarget(pageId: event.pageId, lineId: event.lineId, taskId: event.taskId)
          .resolve(in: workspace, index: index)
        #expect(index.target(ofEvent: id) == general, "\(name): \(id)")
        checked += 1
      }
    }
    #expect(checked > 0)
  }

  @Test func an_event_is_found_by_its_id() throws {
    let line = EventTests.line("l1", [EventTests.run("Call "), EventTests.chip("e1", time: "09:00")])
    let workspace = try TestWorkspace.make(pages: [TestWorkspace.page("doc", document: Document.write([line]))])
    let index = TodoIndex(workspace)
    let day = try #require(LocalDate("2026-11-26"))
    #expect(index.event("e1") == index.events(on: day).first)
    #expect(index.event("e1")?.lineId == "l1")
    #expect(index.event("E1") == nil)
    #expect(index.event("nope") == nil)
    #expect(index.target(ofEvent: "nope") == nil)
    #expect(index.linePlace(ofEvent: "nope") == nil)
  }
}
