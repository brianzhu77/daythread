import Testing

/// The shared cases of moving a line (`fixtures/core/lines/`). The counts only: the rules that read them come with the
/// Core's port of `moveInTree`, `sectionRange`, `heldLabel` and `movedNotice`.
@Suite struct LineCaseCountTests {
  @Test func the_move_cases_are_sixteen() throws {
    #expect(try Fixtures.moveCases().count == 16)
  }

  @Test func the_section_cases_are_twelve() throws {
    #expect(try Fixtures.sectionCases().count == 12)
  }

  @Test func the_words_cases_are_twelve() throws {
    #expect(try Fixtures.lineWordsCases().count == 12)
  }
}
