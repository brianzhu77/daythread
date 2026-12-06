import Testing

@testable import DaythreadCore

/// The Tasks screen's four lists, against `tasks/lists.json`.
@Suite struct TaskListsTests {
  private struct ListCase {
    let name: String
    let entry: JSONObject
    let workspace: Workspace
    let view: TaskLists.View
    let today: LocalDate
    let held: Set<String>

    func made() -> TaskLists {
      TaskLists.of(
        view, in: workspace, index: TodoIndex(workspace, ancestry: true), today: today, holding: held)
    }
  }

  private static func view(named name: String?) throws -> TaskLists.View {
    switch name {
    case "today": .today
    case "upcoming": .upcoming
    case "open": .open
    case "paused": .notToday
    default: throw Fixtures.Missing(path: name ?? "no view")
    }
  }

  private static func listCases() throws -> [ListCase] {
    try Fixtures.cases("tasks/lists.json").map { entry in
      let name = entry["name"]?.stringValue ?? "?"
      return ListCase(
        name: name, entry: entry, workspace: try Fixtures.workspace(of: entry, name),
        view: try view(named: entry["view"]?.stringValue),
        today: try #require(entry["today"]?.stringValue.flatMap(LocalDate.init)),
        held: Set((entry["held"]?.arrayValue ?? []).compactMap(\.stringValue)))
    }
  }

  private static func listCase(_ name: String) throws -> ListCase {
    try #require(try listCases().first { $0.name == name }, "case: \(name)")
  }

  private static func listedRow(_ taskId: String, in lists: TaskLists) throws -> TaskLists.Row {
    try #require(lists.sections.flatMap(\.rows).first { $0.taskId == taskId }, "row: \(taskId)")
  }

  @Test func the_lists_are_the_webs() throws {
    let cases = try Self.listCases()
    #expect(cases.count == 13)  // the-third-group (slice 1e.3a, Task 1)
    for found in cases {
      let lists = found.made()
      let wantedSections = (found.entry["sections"]?.arrayValue ?? []).compactMap(\.objectValue)
      #expect(lists.sections.count == wantedSections.count, "\(found.name)")
      for (section, wanted) in zip(lists.sections, wantedSections) {
        #expect(section.date == wanted["date"]?.stringValue.flatMap(LocalDate.init), "\(found.name)")
        #expect(section.title == wanted["title"]?.stringValue, "\(found.name)")
        let wantedRows = (wanted["rows"]?.arrayValue ?? []).compactMap(\.objectValue)
        #expect(section.rows.map(\.taskId) == wantedRows.compactMap { $0["taskId"]?.stringValue }, "\(found.name)")
        for (shown, expected) in zip(section.rows, wantedRows) {
          let which = "\(found.name): \(shown.taskId)"
          #expect(shown.words == expected["words"]?.stringValue, "\(which)")
          #expect(shown.depth == expected["depth"]?.intValue, "\(which)")
          #expect(shown.parentWords == expected["parent"]?.stringValue, "\(which)")
          #expect(shown.tag == expected["tag"]?.stringValue, "\(which)")
          #expect(shown.tagPassed == expected["passed"]?.boolValue, "\(which)")
          #expect(shown.setAside == expected["setAside"]?.boolValue, "\(which)")
          #expect(shown.repeatName == expected["repeat"]?.stringValue, "\(which)")
          #expect(shown.blockedBy == expected["blockedBy"]?.stringValue, "\(which)")
          #expect(shown.repeatLabel == expected["repeatLabel"]?.stringValue, "\(which)")
        }
      }
      #expect(lists.empty == found.entry["empty"]?.stringValue, "\(found.name)")
    }
  }

  @Test func holds_agrees_with_the_lists() throws {
    for found in try Self.listCases() {
      // Read for one to-do alone, from an index that never walked for ancestry.
      let plain = TodoIndex(found.workspace)
      for view in TaskLists.View.allCases {
        let lists = TaskLists.of(
          view, in: found.workspace, index: TodoIndex(found.workspace, ancestry: true), today: found.today,
          holding: found.held)
        for task in found.workspace.tasks {
          let answer = TaskLists.holds(
            task.id, in: view, workspace: found.workspace, index: plain, today: found.today, holding: found.held)
          #expect(answer == lists.lists(task.id), "\(found.name), \(view): \(task.id)")
        }
      }
    }
  }

  @Test func rows_of_a_to_do_are_each_of_its_items() throws {
    let upcoming = try Self.listCase("upcoming").made()
    let passport = upcoming.rows(of: "editor-task:passport")
    #expect(passport.map(\.date) == [LocalDate("2026-11-29"), LocalDate("2026-12-01")])
    #expect(passport.allSatisfy { $0.view == .upcoming && $0.taskId == "editor-task:passport" })
    #expect(upcoming.row(passport[1])?.tag == "Due")

    let today = try Self.listCase("today-in-document-order").made()
    #expect(today.rows(of: "editor-task:pb").count == 1)
    #expect(today.lists("editor-task:pb"))
    #expect(!today.lists("editor-task:plants"))
  }

  @Test func a_list_holds_a_to_do_once_by_code_units() throws {
    let composed = "\u{E9}"
    let decomposed = "e\u{301}"
    let workspace = try TestWorkspace.make(
      tasks: [
        TestWorkspace.task("t1", title: "First"), TestWorkspace.task("t1", title: "Second"),
        TestWorkspace.task(composed, title: "Composed"), TestWorkspace.task(decomposed, title: "Decomposed"),
      ])
    let today = try #require(LocalDate("2026-11-26"))
    let lists = TaskLists.of(
      .open, in: workspace, index: TodoIndex(workspace, ancestry: true), today: today, holding: [])
    let rows = lists.sections.flatMap(\.rows)
    #expect(rows.map(\.words) == ["First", "Composed", "Decomposed"])
    #expect(rows[1].id != rows[2].id)
    #expect(Set(rows.map(\.id)).count == 3)
    #expect(lists.rows(of: composed).count == 1)
    #expect(lists.rows(of: decomposed).count == 1)
  }

  // Rules no shared case pins, on small worlds. Today is Thu 2026-11-26.

  private static func world(
    today rows: [Block] = [], tomorrow: [Block] = [], yesterday: [Block] = [], tasks: [JSONValue]
  ) throws -> Workspace {
    try TestWorkspace.make(
      pages: [
        TestWorkspace.day("2026-11-25", rows: yesterday), TestWorkspace.day("2026-11-26", rows: rows),
        TestWorkspace.day("2026-11-27", rows: tomorrow),
      ],
      tasks: tasks)
  }

  private static func ids(_ view: TaskLists.View, in workspace: Workspace, holding held: Set<String> = []) throws
    -> [String]
  {
    let today = try #require(LocalDate("2026-11-26"))
    return TaskLists.of(view, in: workspace, index: TodoIndex(workspace, ancestry: true), today: today, holding: held)
      .sections.flatMap(\.rows).map(\.taskId)
  }

  @Test func a_held_done_to_do_stays_listed_in_today_upcoming_and_not_today() throws {
    // `heldWorkspace` draws a held done to-do open (`task-ticks.ts`), whichever list it is in.
    let workspace = try Self.world(
      today: [TestWorkspace.row("planned")], tomorrow: [TestWorkspace.row("later")],
      tasks: [
        TestWorkspace.task("planned", status: "done"), TestWorkspace.task("later", status: "done"),
        TestWorkspace.task("aside", status: "done", paused: true),
      ])
    let held: Set<String> = ["planned", "later", "aside"]
    #expect(try Self.ids(.today, in: workspace, holding: held) == ["planned"])
    #expect(try Self.ids(.upcoming, in: workspace, holding: held) == ["later"])
    #expect(try Self.ids(.notToday, in: workspace, holding: held) == ["aside"])
    for view in TaskLists.View.allCases { #expect(try Self.ids(view, in: workspace).isEmpty, "not held: \(view)") }
  }

  @Test func a_to_do_with_a_blank_title_is_in_none_of_the_lists() throws {
    // `isBlankTask` (`!t.title.trim()`, `workspace.ts`) filters `getDayView`'s lists and `getUpcomingByDate`; JavaScript's
    // `trim` takes a no-break space too.
    let workspace = try Self.world(
      today: [TestWorkspace.row("on-today")], tomorrow: [TestWorkspace.row("on-tomorrow")],
      tasks: [
        TestWorkspace.task("on-today", title: " \u{A0}"), TestWorkspace.task("on-tomorrow", title: ""),
        TestWorkspace.task("free", title: "  "), TestWorkspace.task("aside", title: "\t", paused: true),
      ])
    for view in TaskLists.View.allCases { #expect(try Self.ids(view, in: workspace).isEmpty, "\(view)") }
  }

  @Test func open_lists_what_is_planned_today_or_not_at_all_and_not_what_is_planned_later() throws {
    let workspace = try Self.world(
      today: [TestWorkspace.row("today")], tomorrow: [TestWorkspace.row("tomorrow")],
      yesterday: [TestWorkspace.row("yesterday")],
      tasks: [
        TestWorkspace.task("today"), TestWorkspace.task("tomorrow"), TestWorkspace.task("none"),
        TestWorkspace.task("yesterday"),
      ])
    #expect(try Self.ids(.open, in: workspace) == ["today", "none", "yesterday"])
  }

  @Test func the_menu_key_is_the_lists() throws {
    let today = try Self.listCase("today-in-document-order").made()
    let ferns = "6b409779-f7d2-4798-aeff-4b19e9f3e250"
    let inToday = try Self.listedRow(ferns, in: today)
    #expect(!inToday.setAside)
    #expect(inToday.menuKey == TaskLists.MenuKey(setAside: false, plannedToday: true))

    let aside = try Self.listCase("not-today").made()
    #expect(
      try Self.listedRow("editor-task:plants", in: aside).menuKey
        == TaskLists.MenuKey(setAside: true, plannedToday: false))
    #expect(
      try Self.listedRow(ferns, in: aside).menuKey == TaskLists.MenuKey(setAside: true, plannedToday: true))
  }

  @Test func four_menus_at_most_and_every_row_has_its_own() throws {
    for found in try Self.listCases() {
      let lists = found.made()
      #expect(lists.menus.count <= 4, "\(found.name)")
      for shown in lists.sections.flatMap(\.rows) {
        let menu = try #require(lists.menus[shown.menuKey], "\(found.name): \(shown.taskId)")
        #expect(
          menu
            == RowMenu.tasks(
              setAside: shown.menuKey.setAside, plannedToday: shown.menuKey.plannedToday, today: found.today))
      }
    }
  }

  @Test func spoken_words() throws {
    let open = try Self.listCase("open-in-workspace-order").made()
    let fence = try Self.listedRow("editor-task:pf", in: open)
    #expect(fence.spoken(showingRepeat: true) == "Paint the fence, Unscheduled, Blocked by Buy paint")
    #expect(fence.circleLabel == "Mark Paint the fence done")
    #expect(fence.menuLabel == "Actions for Paint the fence")
    let boxes = try Self.listedRow("editor-task:sb", in: open)
    #expect(boxes.spoken(showingRepeat: true) == "under Clean the garage, Sort the boxes")

    let today = try Self.listCase("today-in-document-order").made()
    let bins = try Self.listedRow("editor-task:tb", in: today)
    #expect(bins.spoken(showingRepeat: true) == "Take out the bins, Repeats every week")
    #expect(bins.spoken(showingRepeat: false) == "Take out the bins")

    let upcoming = try Self.listCase("upcoming").made()
    let plants = try Self.listedRow("editor-task:plants", in: upcoming)
    #expect(plants.spoken(showingRepeat: true) == "Water the plants, Due, Not today")
  }

  @Test func the_answer_moves_the_to_do_between_the_lists() throws {
    let planToday = try Fixtures.taskActionCase("plan-today-from-tasks")
    func lists(_ view: TaskLists.View, _ workspace: Workspace, today: LocalDate) -> TaskLists {
      TaskLists.of(view, in: workspace, index: TodoIndex(workspace, ancestry: true), today: today, holding: [])
    }
    let beforePlan = lists(.open, planToday.before, today: planToday.today)
    #expect(try Self.listedRow(planToday.taskId, in: beforePlan).menuKey == TaskLists.MenuKey(setAside: false, plannedToday: false))
    let afterPlan = lists(.open, planToday.after, today: planToday.today)
    #expect(try Self.listedRow(planToday.taskId, in: afterPlan).menuKey == TaskLists.MenuKey(setAside: false, plannedToday: true))

    // No `from` is sent from Tasks, so the to-do's row stays on today's page: it stays in `Today`.
    let another = try Fixtures.taskActionCase("another-day-for-a-to-do-planned-today")
    let todayBefore = lists(.today, another.before, today: another.today)
    #expect(try Self.listedRow(another.taskId, in: todayBefore).menuKey == TaskLists.MenuKey(setAside: false, plannedToday: true))
    let todayAfter = lists(.today, another.after, today: another.today)
    let stays = try Self.listedRow(another.taskId, in: todayAfter)
    #expect(stays.tag == nil)
    #expect(stays.menuKey == TaskLists.MenuKey(setAside: false, plannedToday: false))
    #expect(!lists(.open, another.after, today: another.today).lists(another.taskId))
    let upcoming = lists(.upcoming, another.after, today: another.today)
    let moved = upcoming.rows(of: another.taskId)
    #expect(moved.map(\.date) == [LocalDate("2026-11-30")])
    #expect(try Self.listedRow(another.taskId, in: upcoming).tag == "Do")

    let index = TodoIndex(another.after, ancestry: true)
    let pageId = try #require(index.dayPageId(on: another.today))
    let page = try #require(another.after.pages.first { $0.id == pageId })
    func block(of taskId: String, in blocks: [Block]) -> Block? {
      for candidate in blocks {
        if candidate.type == "task", candidate.props["taskId"]?.stringValue == taskId { return candidate }
        if let inner = block(of: taskId, in: candidate.children) { return inner }
      }
      return nil
    }
    let stayingRow = try #require(block(of: another.taskId, in: Document.blocks(page.document)))
    let facts = try #require(
      RowFacts.of(row: stayingRow, pageDate: another.today, in: another.after, index: index, today: another.today))
    #expect(facts.marks.contains(.movedTo("Moved to Mon 11/30")))
  }
}
