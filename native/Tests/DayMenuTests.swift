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

  private func titles(on day: String) -> [String] {
    let date = LocalDate(day)!
    return DayMenu.draftMove(label: "Move to", today: date, on: date).items.map(\.title)
  }

  /// §14.4: the web's days after tomorrow, then `Pick date…`; on a Sunday only the calendar.
  @Test func the_drafts_menu_on_each_weekday() {
    for day in ["2026-11-23", "2026-11-24", "2026-11-25", "2026-11-26"] {
      #expect(titles(on: day) == ["Sat 11/28", "Mon 11/30", "Pick date…"], "\(day)")
    }
    #expect(titles(on: "2026-11-27") == ["Mon 11/30", "Pick date…"])
    #expect(titles(on: "2026-11-28") == ["Mon 11/30", "Pick date…"])
    #expect(titles(on: "2026-11-29") == ["Pick date…"])
    let menu = DayMenu.draftMove(label: "Move to", today: today, on: today)
    #expect(menu.title == "Move to")
    #expect(menu.firstPickable == LocalDate("2026-11-27"))
  }

  @Test func its_names_and_title_follow_the_label() {
    let menu = DayMenu.draftMove(label: "Move 2 to-dos to", today: today, on: today)
    #expect(menu.title == "Move 2 to-dos to")
    #expect(
      menu.items.map(\.spokenName) == [
        "Move 2 to-dos to Sat, Nov 28", "Move 2 to-dos to Mon, Nov 30", "Move 2 to-dos to another day",
      ])
  }

  @Test func its_ids_carry_the_day_it_was_made_for() {
    let menu = DayMenu.draftMove(label: "Move to", today: today, on: today)
    let ids = ["day:2026-11-28@2026-11-26", "day:2026-11-30@2026-11-26", "pick@2026-11-26"]
    #expect(menu.items.map(\.id) == ids)
    #expect(menu.madeFor == today)
    let choices: [DayMenu.Choice] = [.day(LocalDate("2026-11-28")!), .day(LocalDate("2026-11-30")!), .pick]
    for (id, choice) in zip(ids, choices) {
      let read = DayGuests.ActionID.choice(of: id)
      #expect(read?.choice == choice && read?.madeFor == today, "\(id)")
    }
    let bare = DayGuests.ActionID.choice(of: "day:2026-11-28")
    #expect(bare?.choice == .day(LocalDate("2026-11-28")!) && bare?.madeFor == nil)
    #expect(DayGuests.ActionID.choice(of: "apply") == nil)
  }

  @Test func an_id_that_is_not_a_days_reads_as_nothing() {
    for id in ["pick@x", "day:bad", "day:2026-11-28@", "@2026-11-26", "skip", "open", "toggle", "add", ""] {
      #expect(DayGuests.ActionID.choice(of: id) == nil, "\(id)")
    }
    let bare = DayGuests.ActionID.choice(of: "pick")
    #expect(bare?.choice == .pick && bare?.madeFor == nil)
  }

  @Test func the_calendars_first_day_follows_the_draft_and_today() {
    let friday = LocalDate("2026-11-27")!
    #expect(DayMenu.draftMove(label: "Move to", today: friday, on: friday).firstPickable == LocalDate("2026-11-28"))
    let sunday = LocalDate("2026-11-29")!
    #expect(DayMenu.draftMove(label: "Move to", today: sunday, on: sunday).firstPickable == LocalDate("2026-11-30"))
    // A draft on a day after today: the day after the draft's day.
    let later = LocalDate("2026-11-30")!
    #expect(DayMenu.draftMove(label: "Move to", today: today, on: later).firstPickable == LocalDate("2026-12-01"))
  }
}
