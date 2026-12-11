import Testing

/// The shared cases of a `@` date (`fixtures/core/dates/reading.json`, `lists/at.json`, `chips/made.json`). The counts
/// only: the rules that read them come with the Core's `DateReading`, `DateList` and `DateChip`.
@Suite struct DateCaseCountTests {
  @Test func the_reading_cases_are_fifty_six() throws {
    #expect(try Fixtures.readingCases().count == 56)
  }

  @Test func the_at_cases_are_twenty() throws {
    #expect(try Fixtures.atCases().count == 20)
  }

  @Test func the_made_cases_are_twelve() throws {
    #expect(try Fixtures.madeCases().count == 12)
  }
}
