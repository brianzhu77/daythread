import DaythreadCore
import Testing

/// The shared cases of a date chip's words (`fixtures/core/dates/chip-labels.json`): the Core words a chip as the web does.
/// This file imports the module without `@testable`, so it also holds that what the editor needs is public.
@Suite struct DateLabelCaseTests {
  private static func day(_ entry: JSONObject, _ key: String) throws -> LocalDate {
    try #require(entry[key]?.stringValue.flatMap { LocalDate($0) }, "\(key)")
  }

  private static func name(_ entry: JSONObject) throws -> String {
    try #require(entry["name"]?.stringValue)
  }

  @Test(arguments: try Fixtures.chipLabelCases())
  func every_chip_label_case_reads_as_the_web(entry: JSONObject) throws {
    let name = try Self.name(entry)
    let date = try Self.day(entry, "date")
    let today = try Self.day(entry, "today")
    let pageDate = entry["pageDate"]?.stringValue.flatMap { LocalDate($0) }
    // The web reads an empty time as none.
    let time = entry["time"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
    let expected = try #require(entry["chipLabel"]?.stringValue, "chipLabel: \(name)")

    let words = DateLabels.chipLabel(date: date, time: time, today: today, pageDate: pageDate)

    #expect(words == expected, "\(name)")
  }

  @Test(arguments: try Fixtures.chipLabelCases())
  func every_picker_label_case_reads_as_the_web(entry: JSONObject) throws {
    let name = try Self.name(entry)
    let date = try Self.day(entry, "date")
    let today = try Self.day(entry, "today")
    let pageDate = entry["pageDate"]?.stringValue.flatMap { LocalDate($0) }
    let expected = try #require(entry["pickerLabel"]?.stringValue, "pickerLabel: \(name)")

    let words = DateLabels.pickerLabel(date, yearOf: pageDate ?? today)

    #expect(words == expected, "\(name)")
  }

  @Test(arguments: try Fixtures.chipLabelCases())
  func every_relative_day_case_reads_as_the_web(entry: JSONObject) throws {
    let name = try Self.name(entry)
    let date = try Self.day(entry, "date")
    let today = try Self.day(entry, "today")
    let expected = try #require(entry["relativeDay"]?.stringValue, "relativeDay: \(name)")

    let words = DateLabels.relativeDay(date, today: today)

    #expect(words == expected, "\(name)")
  }

  @Test(arguments: try Fixtures.chipLabelCases())
  func every_mention_text_case_reads_as_the_web(entry: JSONObject) throws {
    let name = try Self.name(entry)
    let date = try #require(entry["date"], "date: \(name)")
    let pageDate = entry["pageDate"]?.stringValue.flatMap { LocalDate($0) }
    let expected = try #require(entry["mentionText"]?.stringValue, "mentionText: \(name)")
    var props: JSONObject = ["eventId": .string("e"), "date": date]
    if let time = entry["time"], time.stringValue?.isEmpty == false { props["time"] = time }
    let item = JSONValue.object(["type": .string("dateMention"), "props": .object(props)])

    let mention = try #require(DateMention(item), "mention: \(name)")

    #expect(mention.text(pageDate: pageDate) == expected, "\(name)")
  }

  @Test(arguments: ["25:00", "9:5", "9::5", "-5:00", "12:60", "ab:cd"])
  func a_malformed_time_reads_as_none(time: String) throws {
    let date = try #require(LocalDate("2026-11-28"))
    let today = try #require(LocalDate("2026-11-26"))

    let words = DateLabels.chipLabel(date: date, time: time, today: today, pageDate: today)

    #expect(words == "Sat, Nov 28", "\(time)")
  }

  @Test func the_edges_of_a_valid_time_still_read() throws {
    let date = try #require(LocalDate("2026-11-28"))
    let today = try #require(LocalDate("2026-11-26"))

    let midnight = DateLabels.chipLabel(date: date, time: "00:00", today: today, pageDate: today)
    let lastMinute = DateLabels.chipLabel(date: date, time: "23:59", today: today, pageDate: today)

    #expect(midnight == "Sat, Nov 28 · 12 AM")
    #expect(lastMinute == "Sat, Nov 28 · 11:59 PM")
  }

  @Test func a_mention_made_from_json_reads_its_fields() throws {
    let json = #"{"type":"dateMention","props":{"eventId":"e1","date":"2026-11-26","time":"09:30"}}"#
    let badTime = #"{"type":"dateMention","props":{"eventId":"e1","date":"2026-11-26","time":"25:00"}}"#

    let mention = try #require(DateMention(try JSON.parse(json)))
    let untimed = try #require(DateMention(try JSON.parse(badTime)))

    #expect(mention.eventId == "e1")
    #expect(mention.date == LocalDate("2026-11-26"))
    #expect(mention.time == "09:30")
    #expect(untimed.time == nil)
  }
}
