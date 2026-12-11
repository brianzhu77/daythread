import Testing

@testable import DaythreadCore

/// The chip made from `@query`, held to what the web's editor saves (`fixtures/core/chips/made.json`, the web's
/// `withDateChip`, measured in Task 1).
@Suite struct DateChipCaseTests {
  private static func readingOf(_ entry: JSONObject, _ name: String) throws -> DateReading {
    let fields = try #require(entry["reading"]?.objectValue, "reading: \(name)")
    return DateReading(
      date: try #require(fields["date"]?.stringValue.flatMap { LocalDate($0) }, "reading.date: \(name)"),
      time: fields["time"]?.stringValue,
      used: try #require(fields["used"]?.intValue, "reading.used: \(name)"))
  }

  private static let friday = LocalDate("2026-11-27")!

  @Test(arguments: try Fixtures.madeCases())
  func every_made_case_writes_the_web_s_chip(entry: JSONObject) throws {
    let name = try #require(entry["name"]?.stringValue)
    let bounds = try #require(entry["range"]?.arrayValue?.compactMap(\.intValue), "range: \(name)")
    try #require(bounds.count == 2, "range: \(name)")
    let picked = try Self.readingOf(entry, name)
    let eventId = try #require(entry["eventId"]?.stringValue, "eventId: \(name)")
    let after = try #require(entry["after"], "after: \(name)")
    let wantedCaret = try #require(entry["caret"]?.intValue, "caret: \(name)")
    var words = InlineContent(entry["content"])

    let caret = words.makeDateChip(replacing: bounds[0]..<bounds[1], reading: picked, eventId: eventId)

    #expect(words.json.map(JSON.write) == JSON.write(after), "\(name)")
    #expect(caret == wantedCaret, "\(name)")
  }

  @Test func the_chip_is_written_in_the_web_s_key_order() {
    let made = DateChip.make(date: Self.friday, time: nil, eventId: "e1")

    #expect(JSON.write(made) == #"{"type":"dateMention","props":{"eventId":"e1","date":"2026-11-27","time":""}}"#)
  }

  @Test func a_chip_made_with_no_time_reads_back_with_none() throws {
    let untimed = try #require(DateMention(DateChip.make(date: Self.friday, time: nil, eventId: "e1")))
    let timed = try #require(DateMention(DateChip.make(date: Self.friday, time: "15:00", eventId: "e1")))

    #expect(untimed.time == nil)
    #expect(untimed.date == Self.friday)
    #expect(timed.time == "15:00")
  }

  @Test func an_empty_event_id_is_no_chip() {
    #expect(DateMention(DateChip.make(date: Self.friday, time: nil, eventId: "")) == nil)
  }
}

/// The chip made in a line of a page (the editor's pick of a date row).
@Suite struct DateChipPageTests {
  private typealias Caret = EditablePage.Caret

  private static let todoProps = #"{"taskId":"editor-task:t","role":"plan","planDate":"2026-11-26"}"#
  private static let friday = DateReading(date: LocalDate("2026-11-27")!, time: nil, used: 3)
  private static let chipJSON = #"{"type":"dateMention","props":{"eventId":"e1","date":"2026-11-27","time":""}}"#

  @Test func a_chip_made_in_a_line() {
    var page = Lines.editable(Lines.document(Lines.line("p", "Call @fri")), pageDate: LocalDate("2026-11-26"))

    #expect(page.canMakeDateChip(in: "p", replacing: 5..<9))
    #expect(!page.canMakeDateChip(in: "p", replacing: 4..<9))
    let caret = page.makeDateChip(in: "p", replacing: 5..<9, reading: Self.friday, eventId: "e1")

    #expect(caret == Caret(block: "p", offset: 7))
    #expect(
      Lines.written("p", in: page)
        == Lines.block("p", words: [Lines.run("Call "), Self.chipJSON, Lines.run(" ")]))
    #expect(page.document.contains(Self.chipJSON))
  }

  @Test func a_chip_made_in_a_to_do_keeps_its_task() {
    var page = Lines.editable(
      Lines.document(Lines.line("t", "task", props: Self.todoProps, "Pay @fri")), pageDate: LocalDate("2026-11-26"))

    #expect(page.canMakeDateChip(in: "t", replacing: 4..<8))
    let caret = page.makeDateChip(in: "t", replacing: 4..<8, reading: Self.friday, eventId: "e1")

    #expect(caret == Caret(block: "t", offset: 6))
    #expect(
      Lines.written("t", in: page)
        == Lines.block("t", "task", props: Self.todoProps, words: [Lines.run("Pay "), Self.chipJSON, Lines.run(" ")]))
  }

  @Test func an_unreadable_page_makes_none() {
    var page = Lines.editable("not json")

    #expect(!page.canMakeDateChip(in: "p", replacing: 0..<4))
    #expect(page.makeDateChip(in: "p", replacing: 0..<4, reading: Self.friday, eventId: "e1") == nil)
    #expect(page.document == "not json")
  }
}
