import Testing

@testable import DaythreadCore

@Suite struct RowFactsTests {
  static func day(_ text: String) throws -> LocalDate { try #require(LocalDate(text)) }

  static func find(_ id: String, in blocks: [Block]) -> Block? {
    for block in blocks {
      if block.id.hasSameCodeUnits(as: id) { return block }
      if let inner = find(id, in: block.children) { return inner }
    }
    return nil
  }

  /// The facts of the row `blockId` of `pageId`, as a day screen asks for them.
  static func facts(
    _ workspace: Workspace, page pageId: String, block blockId: String, today: LocalDate
  ) throws -> RowFacts? {
    let page = try #require(workspace.page(pageId))
    let block = try #require(find(blockId, in: Document.blocks(page.document)))
    return RowFacts.of(
      row: block, pageDate: page.date, in: workspace, index: TodoIndex(workspace), today: today)
  }

  @Test func facts_are_the_webs() throws {
    let cases = try Fixtures.cases("rows/marks.json")
    #expect(cases.count == 26)
    for entry in cases {
      let name = entry["name"]?.stringValue ?? "?"
      let workspace = try #require(entry["workspace"].flatMap(Workspace.init), "workspace: \(name)")
      let today = try Self.day(try #require(entry["today"]?.stringValue))
      let pageId = try #require(entry["pageId"]?.stringValue)
      let blockId = try #require(entry["blockId"]?.stringValue)
      let found = try Self.facts(workspace, page: pageId, block: blockId, today: today)
      let facts = try #require(found, "facts: \(name)")
      let marks = try #require(entry["marks"]?.objectValue, "marks: \(name)")

      // §11.2's order: Cancelled, the date tag, Since, the repeat, Reference, Moved to.
      var expected: [RowFacts.Mark] = []
      if let words = marks["cancelled"]?.stringValue {
        #expect(words == "Cancelled")
        expected.append(.cancelled)
      }
      if let tag = marks["dateTag"]?.objectValue {
        let text = try #require(tag["text"]?.stringValue)
        let warn = tag["warn"]?.boolValue == true
        expected.append(.dateTag(text, passed: warn))
      }
      if let words = marks["since"]?.stringValue { expected.append(.since(words)) }
      if let words = marks["repeat"]?.stringValue { expected.append(.repeats(name: words)) }
      if let words = marks["reference"]?.stringValue {
        #expect(words == "Reference")
        expected.append(.reference)
      }
      if let words = marks["movedTo"]?.stringValue { expected.append(.movedTo(words)) }

      #expect(facts.marks == expected, "marks: \(name)")
      #expect(facts.blockedBy == marks["blockedBy"]?.stringValue, "blockedBy: \(name)")
      #expect(facts.planForToday == (marks["planForToday"]?.stringValue == "active"), "planForToday: \(name)")
    }
  }

  private static let today = "2026-11-26"

  /// A day page of 2026-11-26 holding one row of `t`, and the workspace around it.
  private func workspace(
    status: String = "open", role: String? = "plan", paused: Bool = false
  ) throws -> Workspace {
    try TestWorkspace.make(
      pages: [TestWorkspace.day(Self.today, rows: [TestWorkspace.row("t", role: role)])],
      tasks: [TestWorkspace.task("t", status: status, paused: paused, createdOn: "2026-11-01")])
  }

  /// The facts of a row of `t` on today's page; the web's block holds `planDate` as a prop, which
  /// `TestWorkspace.row` does not set.
  private func facts(of workspace: Workspace, role: String? = "plan", planDate: String? = RowFactsTests.today) throws
    -> RowFacts
  {
    var props: JSONObject = ["taskId": .string("t")]
    if let role { props["role"] = .string(role) }
    if let planDate { props["planDate"] = .string(planDate) }
    let block = Block(id: "row:t", type: "task", props: props, children: [])
    let today = try Self.day(Self.today)
    let facts = RowFacts.of(row: block, pageDate: today, in: workspace, index: TodoIndex(workspace), today: today)
    return try #require(facts)
  }

  @Test func a_done_row_shows_only_reference() throws {
    let reference = try facts(of: try workspace(status: "done", role: "reference"), role: "reference", planDate: "")
    #expect(reference.marks == [.reference])
    #expect(reference.planForToday == false)
    let plan = try facts(of: try workspace(status: "done"))
    #expect(plan.marks == [])
    #expect(plan.menu == nil)
  }

  @Test func a_cancelled_row_shows_cancelled() throws {
    let facts = try facts(of: try workspace(status: "cancelled"))
    #expect(facts.marks == [.cancelled])
    #expect(facts.menu?.groups.flatMap(\.items).map(\.title) == ["Restore"])
  }

  @Test func a_to_do_typed_and_not_saved_shows_no_marks_and_has_its_rows_menu() throws {
    // A drawn draft's new to-do, as the editor writes the row (`editor-task:` id, role `plan`, the page's day as
    // `planDate`): made by `Workspace.drawing(draft:of:)`, not by the server.
    let today = try Self.day(Self.today)
    let saved = try TestWorkspace.make(
      pages: [TestWorkspace.day(Self.today, rows: [TestWorkspace.row("a")])], tasks: [TestWorkspace.task("a")])
    let words = JSONValue.array([.object(textRun("Water the plants"))])
    let typed = NewBlock.make(.todo, id: "n1", content: words, pageDate: today)
    let drawn = saved.drawing(
      draft: Document.write([typed]), of: "day:\(Self.today)")
    #expect(drawn.task("editor-task:n1") != nil)

    let page = try #require(drawn.page("day:\(Self.today)"))
    let row = try #require(Self.find("n1", in: Document.blocks(page.document)))
    #expect(row.props["role"]?.stringValue == "plan")
    #expect(row.props["planDate"]?.stringValue == Self.today)
    let found = RowFacts.of(row: row, pageDate: page.date, in: drawn, index: TodoIndex(drawn), today: today)
    let facts = try #require(found)
    #expect(facts.marks == [])
    #expect(facts.blockedBy == nil)
    #expect(facts.planForToday == false)
    #expect(facts.menu?.groups.first?.items.map(\.title) == ["Tomorrow · Fri, Nov 27", "Not today"])
    #expect(facts.spoken(regularWidth: true) == nil)
  }

  @Test func a_to_do_made_by_return_from_a_plan_row_reads_as_a_plan_row() throws {
    // The other way the editor makes one: Return at the end of a plan row copies its role and plan day.
    let today = try Self.day(Self.today)
    let start = NewBlock.make(
      .todo, id: "a", content: .array([.object(textRun("First"))]), pageDate: today)
    let saved = try TestWorkspace.make(
      pages: [TestWorkspace.page("day:\(Self.today)", type: "daily", date: Self.today, document: Document.write([start]))],
      tasks: [TestWorkspace.task("editor-task:a")])
    var page = EditablePage(document: Document.write([start]), pageDate: today, makeID: { "n1" })
    let pressed = page.press(.returnKey, at: .init(block: "a", offset: 5))
    let caret = try #require(pressed)
    _ = page.replaceText(in: caret.block, range: 0..<0, with: "Second")
    let drawn = saved.drawing(draft: page.document, of: "day:\(Self.today)")
    let drawnPage = try #require(drawn.page("day:\(Self.today)"))
    let row = try #require(Self.find(caret.block, in: Document.blocks(drawnPage.document)))
    let found = RowFacts.of(row: row, pageDate: drawnPage.date, in: drawn, index: TodoIndex(drawn), today: today)
    let facts = try #require(found)
    #expect(facts.marks == [])
    #expect(facts.planForToday == false)
    #expect(facts.menu?.groups.first?.items.map(\.title) == ["Tomorrow · Fri, Nov 27", "Not today"])
  }

  @Test func a_to_do_the_workspace_does_not_hold_has_no_facts() throws {
    let empty = try TestWorkspace.make(pages: [TestWorkspace.day(Self.today, rows: [TestWorkspace.row("t")])])
    let facts = try facts(of: empty)
    #expect(facts.marks == [] && facts.blockedBy == nil && facts.planForToday == false && facts.menu == nil)
    #expect(facts.repeatName == nil && facts.repeatLabel == nil)
    #expect(facts.blockedByLabel == "Blocked by\u{2026}" && facts.blockers == [])
  }

  @Test func a_day_rows_facts_hold_each_blockers_line() throws {
    let today = Self.today
    let tomorrow = "2026-11-27"
    let workspace = try TestWorkspace.make(
      pages: [
        TestWorkspace.day(today, rows: [TestWorkspace.row("t"), TestWorkspace.row("a")]),
        TestWorkspace.day(tomorrow, rows: [TestWorkspace.row("b")]),
      ],
      tasks: [
        TestWorkspace.task("t", title: "Hang the shelf"), TestWorkspace.task("a", title: "Order tiles"),
        TestWorkspace.task("b", title: "Measure the wall"),
      ],
      rest: [
        ("links", .array([TestWorkspace.link(blocked: "t", blocker: "a"), TestWorkspace.link(blocked: "t", blocker: "b")]))
      ])
    #expect(
      try facts(of: workspace).blockers == [
        Blocker(
          taskId: "a", words: "Order tiles",
          line: Blocker.Line(pageId: "day:\(today)", blockId: "row:a:plan", day: try Self.day(today))),
        Blocker(
          taskId: "b", words: "Measure the wall",
          line: Blocker.Line(pageId: "day:\(tomorrow)", blockId: "row:b:plan", day: try Self.day(tomorrow))),
      ])
  }

  @Test func a_day_rows_facts_hold_each_blockers_line_a_blocker_on_a_document_has_no_day() throws {
    let notes = Document.write([TestWorkspace.row("a")])
    let workspace = try TestWorkspace.make(
      pages: [
        TestWorkspace.day(Self.today, rows: [TestWorkspace.row("t")]),
        TestWorkspace.page("notes", document: notes),
      ],
      tasks: [TestWorkspace.task("t"), TestWorkspace.task("a", title: "Order tiles")],
      rest: [("links", .array([TestWorkspace.link(blocked: "t", blocker: "a")]))])
    let line = try #require(try facts(of: workspace).blockers.first?.line)
    #expect(line.day == nil)
    #expect(line.pageId == "notes")
  }

  @Test func a_day_rows_facts_hold_its_labels() throws {
    // A blocker is in force only while a row of it is on a live page.
    let repeating = try TestWorkspace.make(
      pages: [TestWorkspace.day(Self.today, rows: [TestWorkspace.row("t"), TestWorkspace.row("open")])],
      tasks: [
        TestWorkspace.task("t", title: "Water the plants"), TestWorkspace.task("open"),
        TestWorkspace.task("finished", status: "done"),
      ],
      rest: [
        ("todoRepeats", .array([TestWorkspace.repeatRecord(taskId: "t")])),
        (
          "links",
          .array([TestWorkspace.link(blocked: "t", blocker: "open"), TestWorkspace.link(blocked: "t", blocker: "finished")])
        ),
      ])
    let weekly = try facts(of: repeating)
    #expect(weekly.repeatName == "Repeats every week")
    #expect(weekly.repeatLabel == "Repeat \u{00B7} Every week\u{2026}")
    #expect(weekly.blockedByLabel == "Blocked by 2\u{2026}")
    #expect(weekly.blockers.count == 1)

    let plain = try facts(of: try workspace())
    #expect(plain.repeatName == nil && plain.repeatLabel == "Repeat\u{2026}")
    #expect(plain.blockedByLabel == "Blocked by\u{2026}" && plain.blockers == [])

    let blank = try TestWorkspace.make(
      pages: [TestWorkspace.day(Self.today, rows: [TestWorkspace.row("t")])],
      tasks: [TestWorkspace.task("t", title: "  ")])
    #expect(try facts(of: blank).repeatLabel == nil)

    let done = try TestWorkspace.make(
      pages: [TestWorkspace.day(Self.today, rows: [TestWorkspace.row("t")])],
      tasks: [TestWorkspace.task("t", title: "Water the plants", status: "done")],
      rest: [("todoRepeats", .array([TestWorkspace.repeatRecord(taskId: "t")]))])
    #expect(try facts(of: done).repeatName == nil)
  }

  // MARK: The third group (D59, D60)

  private static let blockedBy = "Blocked by\u{2026}"
  private static let repeatItem = "Repeat\u{2026}"

  private static func actions(_ items: [RowMenu.Item]) -> [RowAction] { items.map(\.action) }

  @Test func the_day_rows_menu_holds_the_third_group_after_cancel_task() throws {
    let menu = try #require(try facts(of: try workspace()).menu)
    try #require(menu.groups.count == 4)
    #expect(menu.groups[2].items.map(\.title) == ["Cancel task"])
    #expect(menu.groups[3].title == nil)
    #expect(menu.groups[3].items.map(\.title) == [Self.blockedBy, Self.repeatItem])
    #expect(Self.actions(menu.groups[3].items) == [.pickBlockers, .editRepeat])
    #expect(menu.groups[3].items.allSatisfy { !$0.destructive })
    #expect(menu.more.suffix(3).map(\.title) == ["Cancel task", Self.blockedBy, Self.repeatItem])
  }

  @Test func the_day_rows_menu_holds_the_third_group_after_cancel_task_for_a_reference_row() throws {
    let reference = try facts(of: try workspace(role: "reference"), role: "reference", planDate: "")
    let menu = try #require(reference.menu)
    #expect(menu.groups.map { $0.items.map(\.title) }.dropLast().last == ["Cancel task"])
    #expect(menu.groups.last?.items.map(\.title) == [Self.blockedBy, Self.repeatItem])
    #expect(menu.more.suffix(3).map(\.title) == ["Cancel task", Self.blockedBy, Self.repeatItem])
  }

  @Test func the_day_rows_menu_holds_the_third_group_on_a_past_day_after_bring_to_today() throws {
    let past = "2026-11-24"
    let workspace = try TestWorkspace.make(
      pages: [TestWorkspace.day(past, rows: [TestWorkspace.row("t")])],
      tasks: [TestWorkspace.task("t", createdOn: "2026-11-01")])
    let block = Block(
      id: "row:t", type: "task", props: ["taskId": .string("t"), "role": .string("plan"), "planDate": .string(past)],
      children: [])
    let found = RowFacts.of(
      row: block, pageDate: try Self.day(past), in: workspace, index: TodoIndex(workspace),
      today: try Self.day(Self.today))
    let menu = try #require(found?.menu)
    #expect(menu.groups.map { $0.items.map(\.title) } == [["Bring to today"], [Self.blockedBy, Self.repeatItem]])
    #expect(menu.swipe.map(\.title) == ["Bring to today"])
    #expect(menu.more.map(\.title) == [Self.blockedBy, Self.repeatItem])
  }

  @Test func a_done_or_cancelled_day_row_has_no_third_group() throws {
    #expect(try facts(of: try workspace(status: "done")).menu == nil)
    let cancelled = try #require(try facts(of: try workspace(status: "cancelled")).menu)
    #expect(cancelled.groups.map { $0.items.map(\.title) } == [["Restore"]])
    #expect(cancelled.more.isEmpty)
  }

  @Test func a_to_do_with_no_words_offers_blocked_by_alone() throws {
    let blank = try TestWorkspace.make(
      pages: [TestWorkspace.day(Self.today, rows: [TestWorkspace.row("t")])],
      tasks: [TestWorkspace.task("t", title: "")])
    let menu = try #require(try facts(of: blank).menu)
    #expect(menu.groups.last?.items.map(\.title) == [Self.blockedBy])
    #expect(menu.more.last?.title == Self.blockedBy)
  }

  @Test func the_third_group_is_in_more_and_not_in_swipe() throws {
    let plan = try #require(try facts(of: try workspace()).menu)
    let reference = try #require(
      try facts(of: try workspace(role: "reference"), role: "reference", planDate: "").menu)
    for menu in [plan, reference] {
      #expect(!menu.swipe.contains { $0.action == .pickBlockers || $0.action == .editRepeat })
      #expect(menu.more.contains { $0.action == .pickBlockers } && menu.more.contains { $0.action == .editRepeat })
    }
  }

  @Test func only_a_task_block_has_facts() throws {
    let workspace = try workspace()
    let paragraph = Block(id: "p", type: "paragraph", props: ["taskId": .string("t")], children: [])
    let today = try Self.day(Self.today)
    #expect(
      RowFacts.of(row: paragraph, pageDate: today, in: workspace, index: TodoIndex(workspace), today: today) == nil)
  }

  @Test func reference_and_moved_to_are_regular_width_only() throws {
    // A history row: the to-do moved on to Friday.
    let moved = try TestWorkspace.make(
      pages: [
        TestWorkspace.day(Self.today, rows: [TestWorkspace.row("t")]),
        TestWorkspace.day("2026-11-27", rows: [TestWorkspace.row("t")]),
      ],
      tasks: [TestWorkspace.task("t")])
    let history = try facts(of: moved)
    #expect(history.marks == [.movedTo("Moved to Fri 11/27")])
    #expect(history.marks(regularWidth: true) == [.movedTo("Moved to Fri 11/27")])
    #expect(history.marks(regularWidth: false) == [])
    #expect(history.spoken(regularWidth: false) == nil)
    #expect(history.spoken(regularWidth: true) == "Moved to Fri 11/27")

    let reference = try facts(of: try workspace(role: "reference"), role: "reference", planDate: "")
    #expect(reference.marks(regularWidth: true) == [.reference])
    #expect(reference.marks(regularWidth: false) == [])
    #expect(reference.planForToday)
  }

  @Test func a_paused_to_do_has_no_mark_of_its_own() throws {
    #expect(try facts(of: try workspace(paused: true)).marks == [])
  }

  @Test func the_spoken_marks_are_one_line_in_order() throws {
    // Due tomorrow, carried since Nov 3 (today's draft applied it, so today's row is no new choice), a weekly
    // repeat, and one blocker.
    var task = try #require(TestWorkspace.task("t", createdOn: "2026-11-03").objectValue)
    task["deadlineOn"] = .string("2026-11-27")
    let workspace = try TestWorkspace.make(
      pages: [
        TestWorkspace.day(Self.today, rows: [TestWorkspace.row("t"), TestWorkspace.row("b")]),
        TestWorkspace.draft(of: "day:\(Self.today)", applied: ["t"]),
      ],
      tasks: [.object(task), TestWorkspace.task("b", title: "Buy paint", createdOn: "2026-11-03")],
      rest: [
        ("todoRepeats", .array([TestWorkspace.repeatRecord(taskId: "t")])),
        ("links", .array([TestWorkspace.link(blocked: "t", blocker: "b")])),
      ])
    let facts = try facts(of: workspace)
    #expect(facts.marks.map(\.words) == ["Due tomorrow", "Since Nov 3", "Repeats every week"])
    // The repeat and `Blocked by` are elements of their own (their controls'), so the marks' element leaves them out.
    #expect(facts.spoken(regularWidth: false) == "Due tomorrow, Since Nov 3")
  }

  @Test func blocked_by_alone_is_not_spoken() throws {
    let workspace = try TestWorkspace.make(
      pages: [TestWorkspace.day(Self.today, rows: [TestWorkspace.row("t"), TestWorkspace.row("b")])],
      tasks: [TestWorkspace.task("t"), TestWorkspace.task("b", title: "Buy paint")],
      rest: [("links", .array([TestWorkspace.link(blocked: "t", blocker: "b")]))])
    let facts = try facts(of: workspace)
    #expect(facts.blockedBy == "Blocked by Buy paint")
    #expect(facts.spoken(regularWidth: false) == nil)
    #expect(facts.spoken(regularWidth: true) == nil)
  }

  @Test func spoken_leaves_out_the_repeat_and_blocked_by() throws {
    // A regular width mark after the repeat, and a line: a plan row for today whose to-do was planned on Friday
    // since. (Since is today's plan row's alone and Reference a reference row's, so no row holds both with Moved to.)
    var task = try #require(TestWorkspace.task("t").objectValue)
    task["deadlineOn"] = .string("2026-11-28")
    let moved = try TestWorkspace.make(
      pages: [
        TestWorkspace.day(Self.today, rows: [TestWorkspace.row("t"), TestWorkspace.row("b")]),
        TestWorkspace.day("2026-11-27", rows: [TestWorkspace.row("t")]),
      ],
      tasks: [.object(task), TestWorkspace.task("b", title: "Buy paint")],
      rest: [
        ("todoRepeats", .array([TestWorkspace.repeatRecord(taskId: "t")])),
        ("links", .array([TestWorkspace.link(blocked: "t", blocker: "b")])),
      ])
    let history = try facts(of: moved)
    #expect(history.marks.map(\.words) == ["Due Sat", "Repeats every week", "Moved to Fri 11/27"])
    #expect(history.blockedBy == "Blocked by Buy paint")
    #expect(history.spoken(regularWidth: true) == "Due Sat, Moved to Fri 11/27")
    #expect(history.spoken(regularWidth: false) == "Due Sat")

    // A reference row: Due tomorrow, the repeat and Reference, and a line.
    var referenced = try #require(TestWorkspace.task("t").objectValue)
    referenced["deadlineOn"] = .string("2026-11-27")
    let reference = try TestWorkspace.make(
      pages: [TestWorkspace.day(Self.today, rows: [TestWorkspace.row("t", role: "reference"), TestWorkspace.row("b")])],
      tasks: [.object(referenced), TestWorkspace.task("b", title: "Buy paint")],
      rest: [
        ("todoRepeats", .array([TestWorkspace.repeatRecord(taskId: "t")])),
        ("links", .array([TestWorkspace.link(blocked: "t", blocker: "b")])),
      ])
    let facts = try facts(of: reference, role: "reference", planDate: "")
    #expect(facts.marks.map(\.words) == ["Due tomorrow", "Repeats every week", "Reference"])
    #expect(facts.spoken(regularWidth: true) == "Due tomorrow, Reference")
    #expect(facts.spoken(regularWidth: false) == "Due tomorrow")
  }

  @Test func the_date_tag_of_a_reference_row_is_worded_against_today() throws {
    // `pageDate: planDate || today`: a reference row has no plan day, so a Due date a day past reads "Was due Wed".
    var task = try #require(TestWorkspace.task("t").objectValue)
    task["deadlineOn"] = .string("2026-11-25")
    let workspace = try TestWorkspace.make(
      pages: [TestWorkspace.day("2026-11-30", rows: [TestWorkspace.row("t", role: "reference")])],
      tasks: [.object(task)])
    let facts = try facts(of: workspace, role: "reference", planDate: nil)
    #expect(facts.marks == [.dateTag("Was due Wed", passed: true), .reference])
  }

  @Test func since_and_moved_to_read_the_rows_plan_date_not_the_pages() throws {
    // The page is today's and the to-do is carried, but the row's own `planDate` is not today: no `Since`.
    let carried = try TestWorkspace.make(
      pages: [
        TestWorkspace.day(Self.today, rows: [TestWorkspace.row("t")]),
        TestWorkspace.draft(of: "day:\(Self.today)", applied: ["t"]),
      ],
      tasks: [TestWorkspace.task("t", createdOn: "2026-11-03")])
    #expect(try facts(of: carried).marks == [.since("Since Nov 3")])
    // ... and it reads as a history row of the day it names, as the web's.
    #expect(try facts(of: carried, planDate: "2026-11-25").marks == [.movedTo("Moved to Thu 11/26")])
    #expect(try facts(of: carried, planDate: "").marks == [])
    #expect(try facts(of: carried, planDate: nil).marks == [])

    // A plan row with no plan day of its own is no history row either.
    let moved = try TestWorkspace.make(
      pages: [TestWorkspace.day("2026-11-27", rows: [TestWorkspace.row("t")])], tasks: [TestWorkspace.task("t")])
    #expect(try facts(of: moved, planDate: "").marks == [])
  }
}
