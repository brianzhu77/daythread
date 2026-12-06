import Testing

@testable import DaythreadCore

@Suite struct RepeatScheduleTests {
  private static func day(_ text: String) throws -> LocalDate { try #require(LocalDate(text), "day: \(text)") }

  @Test func the_next_line_is_the_webs() throws {
    let cases = try Fixtures.cases("repeats/next.json")
    #expect(cases.count == 12)
    for entry in cases {
      let name = entry["name"]?.stringValue ?? "?"
      let record = try #require(entry["repeat"].flatMap(TodoRepeat.init), "repeat: \(name)")
      let today = try #require(entry["today"]?.stringValue.flatMap(LocalDate.init), "today: \(name)")
      let weekStart = try #require(entry["weekStart"]?.intValue, "weekStart: \(name)")
      let line = RepeatEditor.nextLine(record, today: today, weekStartsOnMonday: weekStart == 1)
      #expect(line == entry["line"]?.stringValue, "line: \(name)")
    }
  }

  @Test func the_walk_stops_at_forty_thousand_steps() throws {
    var walked = 0
    let daily = RepeatSchedule.firstOccurrence(
      every: .day, interval: 1, start: try Self.day("2026-01-01"), weekdays: nil, after: try Self.day("2200-01-01"),
      weekStartsOnMonday: false, walked: &walked)
    #expect(daily == nil)
    #expect(walked == 40_000)

    var weeklyWalked = 0
    let weekly = RepeatSchedule.firstOccurrence(
      every: .week, interval: 1, start: try Self.day("2026-01-01"), weekdays: [1, 3, 5],
      after: try Self.day("9000-01-01"), weekStartsOnMonday: false, walked: &weeklyWalked)
    #expect(weekly == nil)
    #expect(weeklyWalked > 0)
    #expect(weeklyWalked <= 120_000)
  }

  @Test func a_month_keeps_its_day_where_it_can() throws {
    var walked = 0
    func monthly(after: String) throws -> LocalDate? {
      RepeatSchedule.firstOccurrence(
        every: .month, interval: 1, start: try Self.day("2026-01-31"), weekdays: nil, after: try Self.day(after),
        weekStartsOnMonday: false, walked: &walked)
    }
    #expect(try monthly(after: "2026-01-31") == Self.day("2026-02-28"))
    #expect(try monthly(after: "2026-02-28") == Self.day("2026-03-31"))
    let yearly = RepeatSchedule.firstOccurrence(
      every: .year, interval: 1, start: try Self.day("2028-02-29"), weekdays: nil, after: try Self.day("2028-02-29"),
      weekStartsOnMonday: false, walked: &walked)
    #expect(yearly == (try Self.day("2029-02-28")))
  }
}
