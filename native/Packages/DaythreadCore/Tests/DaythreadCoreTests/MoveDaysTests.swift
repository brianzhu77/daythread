import Testing

@testable import DaythreadCore

@Suite struct MoveDaysTests {
  @Test func the_days_are_the_webs() throws {
    let cases = try Fixtures.cases("draft/move-days.json")
    #expect(cases.count == 14)
    for entry in cases {
      let today = try #require(entry["today"]?.stringValue.flatMap(LocalDate.init))
      let on = try #require(entry["on"]?.stringValue.flatMap(LocalDate.init))
      let name = "\(today.value) on \(on.value)"
      let days = DraftMove.days(today: today, on: on)
      #expect(days == (try Fixtures.days(entry["days"], name)), "days: \(name)")
      #expect(
        days.map(DayWords.shortLabel) == entry["labels"]?.arrayValue?.compactMap(\.stringValue), "labels: \(name)")
      #expect(
        DraftMove.pickerFirstDay(today: today, on: on).value == entry["pickerFirstDay"]?.stringValue,
        "pickerFirstDay: \(name)")
    }
  }

  @Test func the_words_are_the_webs() throws {
    let words = try Fixtures.object("draft/move-words.json")
    for triple in words["labels"]?.arrayValue ?? [] {
      let entry = try #require(triple.arrayValue)
      let todos = try #require(entry[0].intValue)
      let items = try #require(entry[1].intValue)
      #expect(DraftMove.label(todos: todos, of: items) == entry[2].stringValue, "label \(todos) of \(items)")
    }
    for row in words["moved"]?.arrayValue ?? [] {
      let entry = try #require(row.arrayValue)
      let date = try #require(entry[1].stringValue.flatMap(LocalDate.init))
      #expect(
        DraftMove.movedNotice(moved: try #require(entry[0].intValue), date: date, left: try #require(entry[2].intValue))
          == entry[3].stringValue,
        "moved: \(row)")
    }
    for row in words["dayNames"]?.arrayValue ?? [] {
      let entry = try #require(row.arrayValue)
      let date = try #require(entry[1].stringValue.flatMap(LocalDate.init))
      #expect(DraftMove.dayName(label: try #require(entry[0].stringValue), date: date) == entry[2].stringValue)
    }
    for row in words["anotherDay"]?.arrayValue ?? [] {
      let entry = try #require(row.arrayValue)
      #expect(DraftMove.anotherDayName(label: try #require(entry[0].stringValue)) == entry[1].stringValue)
    }
    #expect(DraftMove.moveTo == words["moveTo"]?.stringValue)
    #expect(DraftMove.anotherDay == words["anotherDayTitle"]?.stringValue)
    #expect(DraftMove.notMovedLater == words["notMovedLater"]?.stringValue)
    #expect(DraftMove.notMovedElsewhere == words["notMovedElsewhere"]?.stringValue)
    // The app's own word, in no fixture: `Pick date` and the horizontal ellipsis.
    #expect(DraftMove.pickDate.unicodeScalars.last?.value == 0x2026)
    #expect(DraftMove.pickDate.hasPrefix("Pick date"))
    for refusal in [DraftMove.notMovedLater, DraftMove.notMovedElsewhere] {
      #expect(refusal.unicodeScalars.map(\.value).contains(0xB7), "\(refusal)")
    }
  }
}
