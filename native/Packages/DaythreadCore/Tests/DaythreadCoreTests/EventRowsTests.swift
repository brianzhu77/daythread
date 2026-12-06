import Testing

@testable import DaythreadCore

/// A day page's events rows (`rowsFor`, `eventsAnchor`, `backLabel`), and where each event's line sits.
@Suite struct EventRowsTests {
  @Test func rows_are_the_webs() throws {
    let file = try Fixtures.object("events/rows.json")
    let cases = try #require(file["cases"]?.arrayValue).compactMap(\.objectValue)
    #expect(!cases.isEmpty)
    for entry in cases {
      let name = entry["name"]?.stringValue ?? "?"
      let workspace = try Fixtures.workspace(of: entry, name)
      // A later day without a page: no blocks, no page of its own.
      if case .null? = entry["pageId"] {
        try Self.checkWithoutAPage(entry, workspace: workspace, name: name)
        continue
      }
      let pageId = try #require(entry["pageId"]?.stringValue, "pageId: \(name)")
      let day = try #require(entry["day"]?.stringValue.flatMap(LocalDate.init), "day: \(name)")
      let page = try #require(workspace.pages.first { $0.id == pageId }, "page: \(name)")
      let made = EventRows.of(blocks: Document.blocks(page.document), pageId: pageId, day: day, index: TodoIndex(workspace))
      try Self.check(made, against: entry, name: name)
    }
  }

  @Test func rows_of_a_later_day_without_a_page_are_the_webs() throws {
    let file = try Fixtures.object("events/rows.json")
    let cases = try #require(file["cases"]?.arrayValue).compactMap(\.objectValue).filter {
      if case .null? = $0["pageId"] { return true }
      return false
    }
    #expect(cases.count == 1)
    for entry in cases {
      let name = entry["name"]?.stringValue ?? "?"
      try Self.checkWithoutAPage(entry, workspace: try Fixtures.workspace(of: entry, name), name: name)
    }
  }

  /// `page={null}`: no blocks and no page id; the anchor is a labelled one before the first line.
  private static func checkWithoutAPage(_ entry: JSONObject, workspace: Workspace, name: String) throws {
    let day = try #require(entry["day"]?.stringValue.flatMap(LocalDate.init), "day: \(name)")
    let made = EventRows.of(blocks: [], pageId: nil, day: day, index: TodoIndex(workspace))
    let anchor = try #require(made?.anchor, "anchor: \(name)")
    #expect(anchor.afterId == nil, "afterId: \(name)")
    #expect(anchor.labelled, "labelled: \(name)")
    try check(made, against: entry, name: name)
  }

  /// The anchor and every row of a case of `events/rows.json`, its words, inks and tap.
  private static func check(_ made: EventRows?, against entry: JSONObject, name: String) throws {
    guard let anchor = entry["anchor"]?.objectValue else {
      #expect(made == nil, "no anchor: \(name)")
      return
    }
    let shown = try #require(made, "rows: \(name)")
    #expect(shown.anchor.afterId == anchor["afterId"]?.stringValue, "afterId: \(name)")
    #expect(shown.anchor.labelled == anchor["labelled"]?.boolValue, "labelled: \(name)")
    let wanted = try #require(entry["rows"]?.arrayValue, "rows: \(name)").compactMap(\.objectValue)
    #expect(shown.rows.count == wanted.count, "row count: \(name)")
    for (row, expected) in zip(shown.rows, wanted) {
      let label = "\(name): \(expected["eventId"]?.stringValue ?? "?")"
      let time = try #require(expected["time"]?.stringValue)
      #expect(row.eventId == expected["eventId"]?.stringValue, "eventId: \(label)")
      #expect(row.time == time, "time: \(label)")
      #expect(row.timeIsQuiet == (time == "All day"), "quiet: \(label)")
      #expect(row.title == expected["title"]?.stringValue, "title: \(label)")
      let ink: EventRows.Row.Ink =
        expected["here"]?.boolValue == true ? .secondary : expected["untitled"]?.boolValue == true ? .tertiary : .label
      #expect(row.titleInk == ink, "ink: \(label)")
      #expect(row.place == expected["place"]?.stringValue, "place: \(label)")
      if let tap = expected["tap"]?.objectValue {
        let target = try #require(row.target, "target: \(label)")
        #expect(target.pageId == tap["pageId"]?.stringValue, "tap page: \(label)")
        #expect(target.blockId == tap["blockId"]?.stringValue, "tap block: \(label)")
        #expect(target.day == tap["date"]?.stringValue.flatMap(LocalDate.init), "tap date: \(label)")
        #expect(target.opensADay, "opens a day: \(label)")
      } else {
        #expect(row.target == nil, "no tap: \(label)")
      }
    }
  }

  @Test func row_times_are_the_webs() throws {
    let times = try #require(try Fixtures.object("events/rows.json")["times"]?.arrayValue).compactMap(\.objectValue)
    #expect(!times.isEmpty)
    for entry in times {
      #expect(EventWords.rowTime(entry["time"]?.stringValue) == entry["text"]?.stringValue, "\(entry["time"] ?? .null)")
    }
  }

  private static func page(
    _ id: String, title: String? = nil, type: String = "document", date: String? = nil, _ blocks: [Block]
  ) -> JSONValue {
    guard case .object(var object) = TestWorkspace.page(id, type: type, date: date, document: Document.write(blocks)) else {
      preconditionFailure("a page object")
    }
    if let title { object["title"] = .string(title) }
    return .object(object)
  }

  private static func heading(_ id: String, _ words: String, level: Int = 2) -> Block {
    Block(id: id, type: "heading", props: ["level": .number(String(level))], content: .array([EventTests.run(words)]))
  }

  private static let chipDay = "2026-11-26"

  @Test func the_index_records_each_holders_to_do_and_section() throws {
    let task = Block(
      id: "r1", type: "task", props: ["taskId": .string("k1"), "role": .string("plan")],
      content: .array([EventTests.run("Write "), EventTests.chip("e1", date: Self.chipDay)]))
    let nested = Block(
      id: "outer", type: "bulletListItem", content: .array([EventTests.run("Outer")]),
      children: [
        Block(
          id: "inner", type: "bulletListItem", content: .array([EventTests.run("Inner ")]),
          children: [EventTests.line("deep", [EventTests.run("Deep "), EventTests.chip("e2", date: Self.chipDay)])])
      ])
    let above = EventTests.line("top", [EventTests.run("Above "), EventTests.chip("e3", date: Self.chipDay)])
    let headed = Block(
      id: "hc", type: "heading", props: ["level": .number("2")],
      content: .array([EventTests.run("Plans for "), EventTests.chip("e4", date: Self.chipDay, time: "10:30")]))
    let day = Self.page(
      "day:2026-11-25", type: "daily", date: "2026-11-25",
      [above, Self.heading("h1", "  TODO  "), task, Self.heading("h2", "Notes"), nested, headed])
    let doc = Self.page(
      "doc", title: "Trip", [EventTests.line("d1", [EventTests.run("Fly "), EventTests.chip("e5", date: Self.chipDay)])])
    let bare = Self.page(
      "bare", title: "", [EventTests.line("b1", [EventTests.run("Go "), EventTests.chip("e6", date: Self.chipDay)])])
    let index = TodoIndex(try TestWorkspace.make(pages: [day, doc, bare], tasks: [TestWorkspace.task("k1")]))
    let wednesday = LocalDate("2026-11-25")
    #expect(index.event("e1")?.taskId == "k1")
    #expect(index.linePlace(ofEvent: "e1") == EventLinePlace(section: "TODO", pageDate: wednesday, pageTitle: "day:2026-11-25"))
    #expect(index.event("e2")?.taskId == nil)
    #expect(index.linePlace(ofEvent: "e2")?.section == "Notes")
    #expect(index.linePlace(ofEvent: "e3")?.section == "")
    #expect(index.linePlace(ofEvent: "e4")?.section == "Plans for @Nov 26, 2026 10:30am")
    #expect(index.linePlace(ofEvent: "e5") == EventLinePlace(section: "", pageDate: nil, pageTitle: "Trip"))
    #expect(index.linePlace(ofEvent: "e6") == EventLinePlace(section: "", pageDate: nil, pageTitle: ""))
  }

  @Test func a_nested_heading_starts_no_section() throws {
    // `sectionTitleOf` walks the top-level blocks only: a heading under another block names nothing below it.
    func nest(_ chipLine: String) -> Block {
      Block(
        id: "outer-\(chipLine)", type: "bulletListItem", content: .array([EventTests.run("Outer")]),
        children: [
          Self.heading("nested-\(chipLine)", "Nested"),
          EventTests.line(chipLine, [EventTests.run("Go "), EventTests.chip("e-\(chipLine)", date: Self.chipDay)]),
        ])
    }
    let under = Self.page("day:2026-11-25", type: "daily", date: "2026-11-25", [Self.heading("top", "Top"), nest("a")])
    let alone = Self.page("day:2026-11-24", type: "daily", date: "2026-11-24", [nest("b")])
    let index = TodoIndex(try TestWorkspace.make(pages: [under, alone]))
    #expect(index.linePlace(ofEvent: "e-a")?.section == "Top")
    #expect(index.linePlace(ofEvent: "e-b")?.section == "")
  }

  private static func rows(of workspace: Workspace, on pageId: String) throws -> EventRows {
    let page = try #require(workspace.pages.first { $0.id == pageId })
    let day = try #require(LocalDate(chipDay))
    return try #require(
      EventRows.of(blocks: Document.blocks(page.document), pageId: pageId, day: day, index: TodoIndex(workspace)))
  }

  @Test func a_page_with_no_title_reads_untitled_in_a_row() throws {
    let bare = Self.page(
      "bare", title: "", [EventTests.line("b1", [EventTests.run("Go "), EventTests.chip("e6", date: Self.chipDay)])])
    let today = Self.page("day:2026-11-26", type: "daily", date: "2026-11-26", [Self.heading("h1", "Events")])
    let rows = try Self.rows(of: try TestWorkspace.make(pages: [today, bare]), on: "day:2026-11-26")
    #expect(rows.rows.map(\.place) == ["Untitled"])
    #expect(rows.rows.first?.target == nil)
  }

  @Test func spoken_label_reads_time_title_place() throws {
    let before = Self.page(
      "day:2026-10-22", type: "daily", date: "2026-10-22",
      [
        Self.heading("n1", "Notes"),
        EventTests.line("y1", [EventTests.run("Standup with Lu "), EventTests.chip("e1", date: Self.chipDay, time: "10:30")]),
      ])
    let today = Self.page("day:2026-11-26", type: "daily", date: "2026-11-26", [Self.heading("h1", "Events")])
    let rows = try Self.rows(of: try TestWorkspace.make(pages: [today, before]), on: "day:2026-11-26")
    #expect(rows.rows.map(\.spokenLabel) == ["10:30 AM, Standup with Lu, Thu, Oct 22 · Notes"])
  }
}
