import Testing

/// The shared cases of a date chip's words (`fixtures/core/dates/chip-labels.json`). The count only: the rules that read
/// them come with the Core's port of `chipLabel`, `pickerLabel` and `relativeDay`.
@Suite struct DateLabelCaseCountTests {
  @Test func the_chip_label_cases_are_twenty_two() throws {
    #expect(try Fixtures.chipLabelCases().count == 22)
  }
}
