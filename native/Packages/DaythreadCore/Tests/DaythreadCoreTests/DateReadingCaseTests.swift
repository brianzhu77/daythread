import DaythreadCore
import Testing

/// The shared cases of what a `@` query reads as (`fixtures/core/dates/reading.json`): the Core reads a query as the
/// web's `readDate` and `mayRead` do. This file imports the module without `@testable`, so it also holds that what the
/// editor needs is public.
@Suite struct DateReadingCaseTests {
  private static func day(_ text: String) throws -> LocalDate {
    try #require(LocalDate(text), "\(text)")
  }

  @Test(arguments: try Fixtures.readingCases())
  func every_reading_case_reads_as_the_web(entry: JSONObject) throws {
    let name = try #require(entry["name"]?.stringValue)
    let query = try #require(entry["query"]?.stringValue, "query: \(name)")
    let anchor = try #require(entry["anchor"]?.stringValue.flatMap { LocalDate($0) }, "anchor: \(name)")
    let expectedMayRead = try #require(entry["mayRead"]?.boolValue as Bool?, "mayRead: \(name)")

    let found = DateReading.read(query, anchor: anchor)

    if let expected = entry["reading"]?.objectValue {
      let date = try #require(expected["date"]?.stringValue.flatMap { LocalDate($0) }, "date: \(name)")
      let used = try #require(expected["used"]?.intValue, "used: \(name)")
      #expect(found?.date == date, "\(name)")
      #expect(found?.time == expected["time"]?.stringValue, "\(name)")
      #expect(found?.used == used, "\(name)")
    } else {
      #expect(found == nil, "\(name)")
    }
    #expect(DateReading.mayRead(query, anchor: anchor) == expectedMayRead, "\(name)")
  }

  @Test func the_query_is_measured_in_utf16() throws {
    let anchor = try Self.day("2026-11-26")

    #expect(DateReading.read("明天3pm", anchor: anchor)?.used == 2)
    // A surrogate pair is one character and two units: never two characters of a date.
    #expect(DateReading.read("🙂", anchor: anchor) == nil)
    // CR LF is one character and two units, both spaces: the web's reading uses 13 units, where characters count 12.
    let crlf = DateReading.read("tomorrow\r\n3pm", anchor: anchor)
    #expect(crlf?.date == (try Self.day("2026-11-27")))
    #expect(crlf?.time == "15:00")
    #expect(crlf?.used == 13)
  }

  @Test func only_ascii_folds() throws {
    let anchor = try Self.day("2026-11-26")

    #expect(DateReading.read("ＴＯＤＡＹ", anchor: anchor) == nil)
    #expect(DateReading.mayRead("ＴＯＤＡＹ", anchor: anchor) == false)
    #expect(DateReading.read("toDAY", anchor: anchor)?.date == anchor)
    // U+017F (long s) upper-cases to S, so a Unicode fold reads `ſun` as Sunday; the web does not.
    #expect(DateReading.read("\u{017F}un", anchor: anchor) == nil)
    #expect(DateReading.mayRead("\u{017F}un", anchor: anchor) == false)
    // Nor is it the `s` of `tues`: the web reads `tue` and leaves it.
    let tue = DateReading.read("tue\u{017F}", anchor: anchor)
    #expect(tue?.date == (try Self.day("2026-12-01")))
    #expect(tue?.used == 3)
    #expect(DateReading.mayRead("tue\u{017F}", anchor: anchor) == false)
    // U+212A (Kelvin) lower-cases to k, so a Unicode fold reads `todayK` as more letters after `today`; the web ends
    // the word there.
    let kelvin = DateReading.read("today\u{212A}", anchor: anchor)
    #expect(kelvin?.date == anchor)
    #expect(kelvin?.used == 5)
    #expect(DateReading.mayRead("today\u{212A}", anchor: anchor) == false)
  }

  @Test func the_years_ahead_end_at_four() throws {
    // 2096-02-29 is behind the anchor; 2097 to 2099 have no leap day, and 2100 (the fourth year ahead) has none
    // either. The web looks no further.
    let anchor = try Self.day("2096-03-01")

    #expect(DateReading.read("2/29", anchor: anchor) == nil)
    // And it does look that far: from 2024-03-01 the next leap day is the fourth year ahead.
    #expect(DateReading.read("2/29", anchor: try Self.day("2024-03-01"))?.date == (try Self.day("2028-02-29")))
  }
}
