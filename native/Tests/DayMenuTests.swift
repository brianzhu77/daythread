import DaythreadCore
import Foundation
import Testing

@testable import DaythreadUI

/// Thursday, the day these tests run on.
private let today = LocalDate("2026-11-26")!

/// The menus of days: the draft's and `Not today`'s, from one value.
@MainActor
@Suite struct DayMenuTests {
  /// `Not today`'s menu is the Core's group as it is, read as a menu of days (moved from `RowMenu.Group`'s items).
  @Test func not_todays_menu_is_the_cores_group() throws {
    let workspace = try copy(
      pages: [page(today, [line("a", "Plans")])], tasks: [task("t1", "Sort the shed", paused: true)])
    let facts = DayFacts.of(day: today, in: workspace, index: TodoIndex(workspace), today: today)
    let group = try #require(facts.notToday?.menu)
    let menu = DayMenu.notToday(group)
    #expect(menu.title == "Another day")
    #expect(menu.items.map(\.title) == ["Tomorrow · Fri 11/27", "This weekend · Sat 11/28", "Next week · Mon 11/30", "Pick date…"])
    #expect(menu.items.map(\.spokenName) == menu.items.map(\.title))
    #expect(
      menu.items.map(\.choice) == [
        .day(LocalDate("2026-11-27")!), .day(LocalDate("2026-11-28")!), .day(LocalDate("2026-11-30")!), .pick,
      ])
    #expect(menu.items.map(\.id) == ["day:2026-11-27", "day:2026-11-28", "day:2026-11-30", "pick"])
    #expect(menu.madeFor == nil && menu.firstPickable == nil)
    #expect(menu.item("pick")?.choice == .pick)
    #expect(menu.item("apply") == nil)
  }
}
