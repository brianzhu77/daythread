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

  /// A blocker as the shared case words it: `line` null reads as no page and no line.
  private struct SeenBlocker: Equatable {
    let taskId: String?
    let words: String?
    let pageId: String?
    let lineId: String?
  }

  @Test func rows_read_blocked_by_and_its_blockers_of_every_shared_case() throws {
    let cases = try Self.listCases()
    #expect(cases.count == 13)
    for found in cases {
      let lists = found.made()
      let wantedRows = (found.entry["sections"]?.arrayValue ?? []).compactMap(\.objectValue)
        .flatMap { ($0["rows"]?.arrayValue ?? []).compactMap(\.objectValue) }
      let shownRows = lists.sections.flatMap(\.rows)
      #expect(shownRows.count == wantedRows.count, "\(found.name)")
      for (shown, expected) in zip(shownRows, wantedRows) {
        let which = "\(found.name): \(shown.taskId)"
        #expect(shown.blockedByLabel == expected["blockedByLabel"]?.stringValue, "\(which)")
        let wanted = (expected["blockers"]?.arrayValue ?? []).compactMap(\.objectValue).map { blocker in
          let line = blocker["line"]?.objectValue
          return SeenBlocker(
            taskId: blocker["taskId"]?.stringValue, words: blocker["words"]?.stringValue,
            pageId: line?["pageId"]?.stringValue, lineId: line?["lineId"]?.stringValue)
        }
        let seen = shown.blockers.map {
          SeenBlocker(taskId: $0.taskId, words: $0.words, pageId: $0.line?.pageId, lineId: $0.line?.blockId)
        }
        #expect(seen == wanted, "\(which)")
      }
    }
  }

  private static func hangTheShelf() throws -> (lists: TaskLists, row: TaskLists.Row) {
    let lists = try Self.listCase("the-third-group").made()
    return (lists, try Self.listedRow("editor-task:hs", in: lists))
  }

  @Test func the_third_group_holds_blocked_by_then_repeat() throws {
    let (lists, hs) = try Self.hangTheShelf()
    #expect(hs.blockedByLabel == "Blocked by 2…")
    let hsMenu = lists.menu(of: hs)
    let keyed = try #require(lists.menus[hs.menuKey])
    let third = [hs.blockedByLabel] + (hs.repeatLabel.map { [$0] } ?? [])
    #expect(hsMenu.groups.count == keyed.groups.count + 1)
    #expect(Array(hsMenu.groups.prefix(keyed.groups.count)) == keyed.groups)
    #expect(hsMenu.groups.last?.title == nil)
    #expect(hsMenu.groups.last?.items.map(\.title) == third)
    #expect(hsMenu.groups.last?.items.map(\.action) == [.pickBlockers, .editRepeat])
    #expect(hsMenu.groups.last?.items.allSatisfy { !$0.destructive } == true)
    #expect(hsMenu.more.count == keyed.more.count + 2)
    #expect(keyed.more.last?.title == "Pick date…")
    #expect(Array(hsMenu.more.prefix(keyed.more.count)) == keyed.more)
    #expect(hsMenu.more.suffix(2).map(\.title) == third)
    #expect(hsMenu.more.suffix(2).map(\.action) == [.pickBlockers, .editRepeat])
    #expect(hsMenu.swipe == keyed.swipe)
  }

  @Test func a_blank_title_offers_blocked_by_alone() throws {
    // A list holds no to-do with no words, so the row is made by hand: its `repeatLabel` is nil.
    let (lists, hs) = try Self.hangTheShelf()
    let blank = TaskLists.Row(
      id: hs.id, taskId: hs.taskId, words: "", depth: hs.depth, parentWords: hs.parentWords, tag: hs.tag,
      tagPassed: hs.tagPassed, setAside: hs.setAside, repeatName: nil, repeatLabel: nil, blockedBy: hs.blockedBy,
      blockedByLabel: "Blocked by…", blockers: [], menuKey: hs.menuKey)
    let blankMenu = lists.menu(of: blank)
    #expect(blankMenu.groups.last?.items == [RowMenu.Item(title: "Blocked by…", action: .pickBlockers, destructive: false)])
    #expect(blankMenu.more.last == RowMenu.Item(title: "Blocked by…", action: .pickBlockers, destructive: false))
  }

  @Test func a_blocker_on_a_document_page_does_not_open() throws {
    let (_, hs) = try Self.hangTheShelf()
    let paint = try #require(hs.blockers.first { $0.taskId == "editor-task:bp" })
    #expect(paint.line?.pageId == "errands")
    #expect(paint.line?.day == nil)
    #expect(paint.opens == nil)
    let tiles = try #require(hs.blockers.first { $0.taskId == "editor-task:ot" })
    #expect(tiles.opens?.day == LocalDate("2026-11-26"))
    #expect(tiles.opens?.blockId == "ot")
    #expect(tiles.line?.day == LocalDate("2026-11-26"))
  }

  @Test func a_done_blocker_counts_but_draws_no_line() throws {
    // `blockedByLabel` counts `linkedBlockers` (in force or not); the line and `blockers` are the blockers in force.
    let workspace = try Self.world(
      today: [TestWorkspace.row("t"), TestWorkspace.row("b")],
      tasks: [TestWorkspace.task("t", title: "Tile"), TestWorkspace.task("b", title: "Buy", status: "done")],
      rest: [("links", .array([TestWorkspace.link(blocked: "t", blocker: "b")]))])
    let today = try #require(LocalDate("2026-11-26"))
    let lists = TaskLists.of(.open, in: workspace, index: TodoIndex(workspace, ancestry: true), today: today, holding: [])
    let tile = try Self.listedRow("t", in: lists)
    #expect(tile.blockedByLabel == "Blocked by 1…")
    #expect(tile.blockers.isEmpty)
    #expect(tile.blockedBy == nil)
  }

  @Test func a_blockers_own_page_wins_for_its_line() throws {
    // `todoLine` (`todos-source.ts`): the row on the to-do's `sourcePageId` page, else its first in page order.
    func task(_ id: String, title: String, sourcePageId: String?) -> JSONValue {
      guard case .object(var object) = TestWorkspace.task(id, title: title) else { return .null }
      if let sourcePageId { object["sourcePageId"] = .string(sourcePageId) }
      return .object(object)
    }
    for (source, wantedDay) in [("day:2026-11-26", "2026-11-26"), (nil, "2026-11-25")] as [(String?, String)] {
      let workspace = try Self.world(
        today: [TestWorkspace.row("t"), TestWorkspace.row("b")], yesterday: [TestWorkspace.row("b")],
        tasks: [TestWorkspace.task("t", title: "Tile"), task("b", title: "Buy", sourcePageId: source)],
        rest: [("links", .array([TestWorkspace.link(blocked: "t", blocker: "b")]))])
      let today = try #require(LocalDate("2026-11-26"))
      let lists = TaskLists.of(.open, in: workspace, index: TodoIndex(workspace, ancestry: true), today: today, holding: [])
      let tile = try Self.listedRow("t", in: lists)
      let line = try #require(tile.blockers.first?.line, "source \(source ?? "none")")
      #expect(line.pageId == "day:\(wantedDay)", "source \(source ?? "none")")
      #expect(line.blockId == "row:b:plan")
      #expect(line.day == LocalDate(wantedDay))
      #expect(tile.blockers.first?.opens?.day == LocalDate(wantedDay))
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
    today rows: [Block] = [], tomorrow: [Block] = [], yesterday: [Block] = [], tasks: [JSONValue],
    rest: [(String, JSONValue)] = []
  ) throws -> Workspace {
    try TestWorkspace.make(
      pages: [
        TestWorkspace.day("2026-11-25", rows: yesterday), TestWorkspace.day("2026-11-26", rows: rows),
        TestWorkspace.day("2026-11-27", rows: tomorrow),
      ],
      tasks: tasks, rest: rest)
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
    #expect(fence.spoken == "Paint the fence, Unscheduled")
    #expect(fence.circleLabel == "Mark Paint the fence done")
    #expect(fence.menuLabel == "Actions for Paint the fence")
    let boxes = try Self.listedRow("editor-task:sb", in: open)
    #expect(boxes.spoken == "under Clean the garage, Sort the boxes")

    // The repeat's name is the mark's own element (a button), never the words' (1e.3a, Task 8).
    let today = try Self.listCase("today-in-document-order").made()
    let bins = try Self.listedRow("editor-task:tb", in: today)
    #expect(bins.repeatName == "Repeats every week")
    #expect(bins.spoken == "Take out the bins")

    let upcoming = try Self.listCase("upcoming").made()
    let plants = try Self.listedRow("editor-task:plants", in: upcoming)
    #expect(plants.spoken == "Water the plants, Due, Not today")
  }

  /// The `Blocked by` line is its own VoiceOver element from 1e.3b (Task 6): the words no longer say it.
  @Test func spoken_leaves_out_blocked_by() throws {
    let open = try Self.listCase("open-in-workspace-order").made()
    let fence = try Self.listedRow("editor-task:pf", in: open)
    #expect(fence.blockedBy == "Blocked by Buy paint", "a row with a line: the check would not tell otherwise")
    #expect(!fence.spoken.contains("Blocked by"), "\(fence.spoken)")
  }

  /// A blocker's ids compare by code units (JavaScript's `===`), as `ItemID`'s do: one changed only in its Unicode
  /// normalisation is another blocker, so the row is another row and its cell is reconfigured. Its words compare as
  /// `String`s; equal blockers hash alike.
  @Test func a_blockers_ids_compare_by_code_units() {
    let nfc = "caf\u{E9}", nfd = "cafe\u{301}"
    #expect(nfc == nfd, "canonically equal: the check would not tell otherwise")
    func blocker(task: String = "t", page: String = "p", block: String = "b") -> TaskLists.Blocker {
      TaskLists.Blocker(
        taskId: task, words: "Buy paint",
        line: TaskLists.Blocker.Line(pageId: page, blockId: block, day: LocalDate("2026-11-26")))
    }
    #expect(blocker(task: nfc) != blocker(task: nfd), "the task id")
    #expect(blocker(page: nfc) != blocker(page: nfd), "the page id")
    #expect(blocker(block: nfc) != blocker(block: nfd), "the block id")
    #expect(Set([blocker(block: nfc), blocker(block: nfd)]).count == 2)
    #expect(blocker(block: nfc) == blocker(block: nfc))
    #expect(blocker(block: nfc).hashValue == blocker(block: nfc).hashValue)
    let accented = TaskLists.Blocker(taskId: "t", words: nfc, line: nil)
    #expect(accented == TaskLists.Blocker(taskId: "t", words: nfd, line: nil), "the words as Strings")
    #expect(accented.hashValue == TaskLists.Blocker(taskId: "t", words: nfd, line: nil).hashValue)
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
