import Testing

@testable import DaythreadCore
@testable import DaythreadUI

/// How a Calendar row, a day's header and its card are drawn, read with no window (§16.3, §16.4).
@MainActor
@Suite struct CalendarLookTests {
  private static let thursday = LocalDate("2026-11-26")!

  private static let paint = CalendarTasks.Row(taskId: "paint", words: "Buy paint", tag: "Due Fri", tagPassed: false)

  private func drawn(_ shown: CalendarTasks.Row, quiet: Bool = false, accessibilitySize: Bool = false)
    -> CalendarTaskRowLook
  {
    CalendarTaskRowLook(row: shown, quiet: quiet, accessibilitySize: accessibilitySize)
  }

  private func shownDay(_ date: String) throws -> CalendarDays.Day {
    let shown = try CalendarFixtures.days(from: Self.thursday, today: Self.thursday)
    return try #require(shown.days.first { $0.date == LocalDate(date)! }, "no day \(date)")
  }

  @Test func the_quiet_inks() {
    #expect(drawn(Self.paint, quiet: true).wordsInk == .secondary)
    #expect(drawn(Self.paint, quiet: true).squareInk == .quaternary)
    #expect(drawn(Self.paint).wordsInk == .label)
    #expect(drawn(Self.paint).squareInk == .tertiary)
  }

  @Test func a_passed_tag_is_red() {
    let passed = CalendarTasks.Row(taskId: "paint", words: "Buy paint", tag: "Was due Mon", tagPassed: true)
    let passedWithNoTag = CalendarTasks.Row(taskId: "paint", words: "Buy paint", tag: nil, tagPassed: true)
    #expect(drawn(passed).tagIsRed)
    #expect(!drawn(passedWithNoTag).tagIsRed)
    #expect(!drawn(Self.paint).tagIsRed)
  }

  @Test func the_tag_goes_under_the_words_only_at_the_accessibility_sizes() {
    #expect(!drawn(Self.paint).tagUnderWords)
    #expect(drawn(Self.paint, accessibilitySize: true).tagUnderWords)
  }

  @Test func the_spoken_row() {
    #expect(drawn(Self.paint).spoken == "Buy paint, Due Fri")
    let untagged = CalendarTasks.Row(taskId: "paint", words: "Buy paint", tag: nil, tagPassed: false)
    #expect(drawn(untagged).spoken == "Buy paint")
  }

  @Test func the_header_parts() throws {
    typealias Part = CalendarDayLook.Part
    #expect(
      CalendarDayLook.header(of: try shownDay("2026-11-26")) == [
        Part(text: "Nov 26", ink: .label, weight: .header), Part(text: " \u{00B7} Today", ink: .tint, weight: .semibold),
        Part(text: " \u{00B7} Thursday", ink: .secondary, weight: .regular),
      ])
    #expect(
      CalendarDayLook.header(of: try shownDay("2026-11-27"))[1]
        == Part(text: " \u{00B7} Tomorrow", ink: .secondary, weight: .semibold))
    let saturday = try shownDay("2026-11-28")
    #expect(saturday.unopened)
    #expect(
      CalendarDayLook.header(of: saturday) == [
        Part(text: "Nov 28", ink: .secondary, weight: .header),
        Part(text: " \u{00B7} Saturday", ink: .secondary, weight: .regular),
      ])
  }

  @Test func the_spoken_card() throws {
    let today = try #require(try shownDay("2026-11-26").card)
    #expect(CalendarDayLook.spokenCard(today) == "Today, Wrote the plan \u{00B7} Called Lu")
  }
}
