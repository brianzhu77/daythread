import Testing

/// The shared cases of the `/` menu's items (`fixtures/core/lists/slash.json`). The count only: the rules that read them
/// come with the Core's `SlashList`.
@Suite struct SlashCaseCountTests {
  @Test func the_slash_cases_are_twenty_four() throws {
    #expect(try Fixtures.slashCases().count == 24)
  }
}
