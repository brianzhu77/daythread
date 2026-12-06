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

  /// The page each `page` or `trash` case shows, read off the case's workspace by hand: the live page (an empty trash
  /// stamp is live), or the page in Trash.
  private static let shownPages = [
    "a-live-page": "day:2026-10-22",
    "a-live-page-earlier": "day:2026-10-21",
    "a-live-page-later": "day:2026-10-23",
    "in-trash-earlier": "day:2026-10-21",
    "in-trash-today": "day:2026-10-22",
    "a-later-page-in-trash-with-a-new-live-one": "day:2026-10-23:2",
    "an-empty-trash-stamp-today": "day:2026-10-22",
    "an-empty-trash-stamp-earlier": "day:2026-10-21",
    "an-empty-trash-stamp-later": "day:2026-10-23",
  ]

  @Test func the_days_state_is_the_webs() throws {
    let cases = try Fixtures.cases("day-page/states.json")
    #expect(cases.count == 13)
    for entry in cases {
      let name = entry["name"]?.stringValue ?? "?"
      let workspace = try Fixtures.workspace(of: entry, name)
      let date = try #require(entry["date"]?.stringValue.flatMap(LocalDate.init), "date: \(name)")
      let today = try #require(entry["today"]?.stringValue.flatMap(LocalDate.init), "today: \(name)")
      let state = DayState.of(date, today: today, in: workspace)
      #expect(Self.named(state) == entry["state"]?.stringValue, "\(name)")
      switch state {
      case .page(let shown):
        #expect(shown.id == Self.shownPages[name], "the live page: \(name)")
        #expect(shown.date == date && (shown.trashedAt ?? "").isEmpty, "live and dated: \(name)")
      case .trash(let shown):
        #expect(shown.id == Self.shownPages[name], "the page in Trash: \(name)")
        #expect(shown.date == date && !(shown.trashedAt ?? "").isEmpty, "in Trash and dated: \(name)")
      case .future, .make:
        #expect(Self.shownPages[name] == nil, "no page shown: \(name)")
      }
    }
  }
}
