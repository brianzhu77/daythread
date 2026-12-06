import Testing

@testable import DaythreadCore

/// The Calendar's fixed words and its date words (`calendar-days.ts`), against `calendar/words.json`.
@Suite struct CalendarWordsTests {
  @Test func the_words_are_the_webs() throws {
    let file = try Fixtures.object("calendar/words.json")
    #expect(file["daysShown"]?.intValue == CalendarDays.daysShown)
    #expect(file["loading"]?.stringValue == CalendarDays.loading)
    let history = try #require(file["history"]?.objectValue)
    #expect(history["withPage"]?.stringValue == CalendarDays.historyWithPage)
    #expect(history["withoutPage"]?.stringValue == CalendarDays.historyWithoutPage)

    let titles = try #require(file["cards"]?.arrayValue).compactMap(\.arrayValue)
    #expect(titles.count == 7)
    for entry in titles {
      let date = try #require(entry.first?.stringValue.flatMap(LocalDate.init), "\(entry)")
      let today = try #require(entry.dropFirst().first?.stringValue.flatMap(LocalDate.init), "\(entry)")
      let title = CalendarDays.Relative(date, today: today)?.word ?? DayWords.weekday(date)
      #expect(title == entry.last?.stringValue, "card: \(date.value)")
    }

    let headings = try #require(file["headers"]?.arrayValue).compactMap(\.arrayValue)
    #expect(headings.count == 10)
    for entry in headings {
      let date = try #require(entry.first?.stringValue.flatMap(LocalDate.init), "\(entry)")
      #expect(DayWords.monthDay(date) == entry.dropFirst().first?.stringValue, "monthDay: \(date.value)")
      #expect(DayWords.fullWeekday(date) == entry.last?.stringValue, "fullWeekday: \(date.value)")
    }
  }
}
