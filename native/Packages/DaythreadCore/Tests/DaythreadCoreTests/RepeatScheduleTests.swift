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

  /// `RepeatRule` reads any whole interval from 1: a walk whose steps leave `Int` ends with no day, never a trap.
  @Test func an_interval_past_any_date_ends_the_walk_without_a_trap() throws {
    let today = try Self.day("2026-11-26")
    let shapes: [(every: String, weekdays: JSONValue?)] = [
      ("week", .array([.number("1"), .number("4")])), ("week", nil), ("day", nil), ("month", nil), ("year", nil),
    ]
    for interval in [Int.max / 2, Int.max] {
      for shape in shapes {
        let written = TestWorkspace.repeatRecord(
          taskId: "t", every: shape.every, interval: .number(String(interval)), weekdays: shape.weekdays)
        let found = try #require(TodoRepeat(written), "\(shape.every) \(interval)")
        for monday in [false, true] {
          #expect(found.nextDay(finishedOn: today, weekStartsOnMonday: monday) == nil, "\(shape.every) \(interval)")
          #expect(
            RepeatEditor.nextLine(found, today: today, weekStartsOnMonday: monday) == "Ends after this one",
            "line: \(shape.every) \(interval)")
        }
      }
    }
  }

  // Read from the web's functions (`nextDay`, `occurrence`), not from a shared case.
  @Test func finished_late_counts_from_the_finish_day() throws {
    let late = try Self.day("2026-12-05")
    let weekly = try #require(TodoRepeat(TestWorkspace.repeatRecord(taskId: "t")))
    #expect(weekly.nextDay(finishedOn: late, weekStartsOnMonday: false) == (try Self.day("2026-12-10")))
    let whenDone = try #require(
      TodoRepeat(TestWorkspace.repeatRecord(taskId: "t", every: "day", interval: .number("3"), from: "done")))
    #expect(whenDone.nextDay(finishedOn: late, weekStartsOnMonday: false) == (try Self.day("2026-12-08")))
  }

  // Read from the web's `occurrence`, not from a shared case.
  @Test func a_month_from_the_29th_or_30th_crosses_february_and_returns() throws {
    var walked = 0
    func monthly(from start: String, after: String) throws -> String? {
      RepeatSchedule.firstOccurrence(
        every: .month, interval: 1, start: try Self.day(start), weekdays: nil, after: try Self.day(after),
        weekStartsOnMonday: false, walked: &walked)?.value
    }
    #expect(try monthly(from: "2027-01-29", after: "2027-01-29") == "2027-02-28")
    #expect(try monthly(from: "2027-01-29", after: "2027-02-28") == "2027-03-29")
    #expect(try monthly(from: "2028-01-29", after: "2028-01-29") == "2028-02-29")
    #expect(try monthly(from: "2028-01-29", after: "2028-02-29") == "2028-03-29")
    #expect(try monthly(from: "2027-01-30", after: "2027-01-30") == "2027-02-28")
    #expect(try monthly(from: "2027-01-30", after: "2027-02-28") == "2027-03-30")
    #expect(try monthly(from: "2028-01-30", after: "2028-01-30") == "2028-02-29")
    #expect(try monthly(from: "2028-01-30", after: "2028-02-29") == "2028-03-30")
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
