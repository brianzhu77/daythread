import Testing

@testable import DaythreadCore

/// A Tasks row's menu (`listRowMenu`), against `tasks/menus.json`.
@Suite struct TaskMenuTests {
  private static func action(of intent: JSONObject?, today: LocalDate) throws -> RowAction {
    switch intent?["kind"]?.stringValue {
    case "plan":
      let day = try #require(intent?["date"]?.stringValue.flatMap(LocalDate.init))
      return day == today ? .bringToToday : .move(day)
    case "not-today": return .notToday
    case "pick": return .pickDate
    default: throw Fixtures.Missing(path: "intent")
    }
  }

  @Test func the_menus_are_the_webs() throws {
    let cases = try Fixtures.cases("tasks/menus.json")
    #expect(cases.count == 28)
    for entry in cases {
      let paused = entry["paused"]?.boolValue == true
      let plannedToday = entry["plannedToday"]?.boolValue == true
      let today = try #require(entry["today"]?.stringValue.flatMap(LocalDate.init))
      let name = "paused \(paused), planned today \(plannedToday), today \(today.value)"
      let menu = RowMenu.tasks(setAside: paused, plannedToday: plannedToday, today: today)

      let wantedGroups = (entry["groups"]?.arrayValue ?? []).compactMap(\.objectValue)
      #expect(menu.groups.count == wantedGroups.count, "\(name)")
      for (group, wanted) in zip(menu.groups, wantedGroups) {
        #expect(group.title == wanted["title"]?.stringValue, "\(name)")
        let wantedItems = (wanted["items"]?.arrayValue ?? []).compactMap(\.objectValue)
        #expect(group.items.map(\.title) == wantedItems.compactMap { $0["label"]?.stringValue }, "\(name)")
        let wantedActions = try wantedItems.map { try Self.action(of: $0["intent"]?.objectValue, today: today) }
        #expect(group.items.map(\.action) == wantedActions, "\(name)")
        #expect(group.items.allSatisfy { !$0.destructive }, "\(name)")
      }

      // The swipe is the first item alone, with the short title.
      let first = try #require(menu.groups.first?.items.first)
      let swipeTitle = plannedToday ? "Not today" : paused ? "Bring back" : "Plan today"
      #expect(menu.swipe == [RowMenu.Item(title: swipeTitle, action: first.action, destructive: false)], "\(name)")
      #expect(menu.more == menu.groups.last?.items, "\(name)")
    }
  }

  private static func todayInDocumentOrder() throws -> TaskLists {
    let entry = try #require(try Fixtures.cases("tasks/lists.json").first { $0["name"]?.stringValue == "today-in-document-order" })
    let workspace = try Fixtures.workspace(of: entry, "today-in-document-order")
    let today = try #require(entry["today"]?.stringValue.flatMap(LocalDate.init))
    return TaskLists.of(
      .today, in: workspace, index: TodoIndex(workspace, ancestry: true), today: today,
      holding: Set((entry["held"]?.arrayValue ?? []).compactMap(\.stringValue)))
  }

  @Test func a_rows_menu_holds_repeat_in_its_third_group() throws {
    let lists = try Self.todayInDocumentOrder()
    let rows = lists.sections.flatMap(\.rows)
    let bins = try #require(rows.first { $0.words == "Take out the bins" })
    let bag = try #require(rows.first { $0.words == "Pack the bag" })

    let binsMenu = lists.menu(of: bins)
    #expect(binsMenu.groups.map(\.title) == [nil, "Another day", nil])
    let blockedBy = RowMenu.Item(title: "Blocked by…", action: .pickBlockers, destructive: false)
    #expect(
      binsMenu.groups.last?.items == [
        blockedBy, RowMenu.Item(title: "Repeat · Every week…", action: .editRepeat, destructive: false),
      ])

    let bagMenu = lists.menu(of: bag)
    #expect(
      bagMenu.groups.last?.items == [blockedBy, RowMenu.Item(title: "Repeat…", action: .editRepeat, destructive: false)])
    #expect(
      bagMenu.more.map(\.title) == [
        "Tomorrow · Fri 11/27", "This weekend · Sat 11/28", "Next week · Mon 11/30", "Pick date…", "Blocked by…",
        "Repeat…",
      ])

    let keyed = try #require(lists.menus[bag.menuKey])
    #expect(bagMenu.swipe == keyed.swipe)
    #expect(Array(bagMenu.groups.prefix(2)) == keyed.groups)
  }

  @Test func the_four_stored_menus_hold_no_repeat() throws {
    let lists = try Self.todayInDocumentOrder()
    #expect(!lists.menus.isEmpty)
    for menu in lists.menus.values {
      #expect(!menu.groups.contains { $0.items.contains { $0.action == .editRepeat } })
      #expect(!menu.more.contains { $0.action == .editRepeat })
      #expect(!menu.groups.contains { $0.items.contains { $0.action == .pickBlockers } })
      #expect(!menu.more.contains { $0.action == .pickBlockers })
    }
  }
}
