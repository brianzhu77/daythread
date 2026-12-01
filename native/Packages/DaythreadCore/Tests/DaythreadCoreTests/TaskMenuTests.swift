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
}
