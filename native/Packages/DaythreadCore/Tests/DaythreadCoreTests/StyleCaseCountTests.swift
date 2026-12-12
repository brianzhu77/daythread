import Testing

/// The shared cases of a style toggled over a selection (`fixtures/core/styles/toggle.json`).
@Suite struct StyleCaseCountTests {
  @Test func the_shared_cases_are_all_there() throws {
    #expect(try Fixtures.toggleCases().count == 22)
  }
}
