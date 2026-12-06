import Testing

@testable import DaythreadCore

/// What the day screen shows for a date (`dayScreenState` in `day-state.ts`), against `day-page/states.json`.
@Suite struct DayStateTests {
  private static func named(_ state: DayState) -> String {
    switch state {
    case .page: "page"
    case .future: "future"
    case .trash: "trash"
    case .make: "make"
    }
  }

  @Test func the_days_state_is_the_webs() throws {
    let cases = try Fixtures.cases("day-page/states.json")
    #expect(cases.count == 10)
    for entry in cases {
      let name = entry["name"]?.stringValue ?? "?"
      let workspace = try Fixtures.workspace(of: entry, name)
      let date = try #require(entry["date"]?.stringValue.flatMap(LocalDate.init), "date: \(name)")
      let today = try #require(entry["today"]?.stringValue.flatMap(LocalDate.init), "today: \(name)")
      let state = DayState.of(date, today: today, in: workspace)
      #expect(Self.named(state) == entry["state"]?.stringValue, "\(name)")
      switch state {
      case .page(let shown):
        #expect(shown == workspace.dayPage(date), "the live page: \(name)")
      case .trash(let shown):
        #expect(shown == workspace.trashedDayPage(date), "the page Restore brings back: \(name)")
      case .future, .make:
        break
      }
    }
  }
}
