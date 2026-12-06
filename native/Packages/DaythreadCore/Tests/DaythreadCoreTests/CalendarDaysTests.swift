import Testing

@testable import DaythreadCore

/// The Calendar's ten days (`calendarDays` in `calendar-days.ts`), against `calendar/days.json`.
@Suite struct CalendarDaysTests {
  /// `from-today`'s world: Thursday 2026-11-26, its pages and to-dos (the other cases share it).
  static func calendarWorld() throws -> Workspace {
    let entry = try #require(try Fixtures.cases("calendar/days.json").first { $0["name"]?.stringValue == "from-today" })
    return try Fixtures.workspace(of: entry, "from-today")
  }

  @Test func the_calendar_days_are_the_webs() throws {
    let cases = try Fixtures.cases("calendar/days.json")
    #expect(cases.count == 5)
    for entry in cases {
      let name = entry["name"]?.stringValue ?? "?"
      let workspace = try Fixtures.workspace(of: entry, name)
      let from = try #require(entry["from"]?.stringValue.flatMap(LocalDate.init), "from: \(name)")
      let today = try #require(entry["today"]?.stringValue.flatMap(LocalDate.init), "today: \(name)")
      let made = CalendarDays.of(from: from, today: today, in: workspace, index: TodoIndex(workspace, ancestry: true))
      #expect(made.from == from, "from: \(name)")
      #expect(made.today == today, "today: \(name)")
      let wantedDays = try #require(entry["days"]?.arrayValue, "days: \(name)").compactMap(\.objectValue)
      #expect(made.days.count == wantedDays.count, "day count: \(name)")
      for (shown, wanted) in zip(made.days, wantedDays) {
        let which = "\(name): \(wanted["date"]?.stringValue ?? "?")"
        #expect(shown.date.value == wanted["date"]?.stringValue, "date: \(which)")
        #expect(shown.monthDay == wanted["monthDay"]?.stringValue, "monthDay: \(which)")
        #expect(shown.relative?.word == wanted["relative"]?.stringValue, "relative: \(which)")
        #expect(shown.weekday == wanted["weekday"]?.stringValue, "weekday: \(which)")
        #expect(shown.unopened == wanted["unopened"]?.boolValue, "unopened: \(which)")
        if let wantedCard = wanted["card"]?.objectValue {
          #expect(shown.card?.title == wantedCard["title"]?.stringValue, "card title: \(which)")
          #expect(shown.card?.preview == wantedCard["preview"]?.stringValue, "card preview: \(which)")
        } else {
          #expect(shown.card == nil, "no card: \(which)")
        }
        #expect(shown.history == wanted["history"]?.stringValue, "history: \(which)")
        let wantedRows = try #require(wanted["rows"]?.arrayValue, "rows: \(which)").compactMap(\.objectValue)
        #expect(shown.rows.map(\.taskId) == wantedRows.compactMap { $0["taskId"]?.stringValue }, "row ids: \(which)")
        for (listed, expected) in zip(shown.rows, wantedRows) {
          let rowName = "\(which): \(listed.taskId)"
          let words = try #require(expected["words"]?.stringValue, "words: \(rowName)")
          let tag = expected["tag"]?.stringValue
          #expect(listed.words == words, "words: \(rowName)")
          #expect(listed.tag == tag, "tag: \(rowName)")
          #expect(listed.tagPassed == expected["passed"]?.boolValue, "passed: \(rowName)")
          #expect(listed.spoken == (tag.map { "\(words), \($0)" } ?? words), "spoken: \(rowName)")
        }
      }
    }
  }

  @Test func the_spoken_header() throws {
    let workspace = try Self.calendarWorld()
    let from = try #require(LocalDate("2026-12-05"))
    let made = CalendarDays.of(from: from, today: from, in: workspace, index: TodoIndex(workspace, ancestry: true))
    #expect(made.days.first?.spokenHeader == "Dec 5, Today, Saturday")
    #expect(made.days.dropFirst().first?.spokenHeader == "Dec 6, Tomorrow, Sunday")
    let later = CalendarDays.of(
      from: try #require(LocalDate("2026-12-06")), today: try #require(LocalDate("2026-11-26")), in: workspace,
      index: TodoIndex(workspace, ancestry: true))
    #expect(later.days.first?.spokenHeader == "Dec 6, Sunday")
  }

  @Test func ten_days_from_any_first_day() throws {
    let workspace = try Self.calendarWorld()
    let from = try #require(LocalDate("2026-12-28"))
    let made = CalendarDays.of(
      from: from, today: try #require(LocalDate("2026-11-26")), in: workspace,
      index: TodoIndex(workspace, ancestry: true))
    #expect(made.days.count == 10)
    #expect(CalendarDays.daysShown == 10)
    #expect(made.days.first?.date == from)
    for (earlier, later) in zip(made.days, made.days.dropFirst()) {
      #expect(earlier.date.days(to: later.date) == 1, "\(earlier.date.value) then \(later.date.value)")
    }
  }

  @Test func none_has_no_day() {
    #expect(CalendarDays.none.days.isEmpty)
    #expect(CalendarDays.none.from.value == "1970-01-01")
    #expect(CalendarDays.none.today.value == "1970-01-01")
  }
}
