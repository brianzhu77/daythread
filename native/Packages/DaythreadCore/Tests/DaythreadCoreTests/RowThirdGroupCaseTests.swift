import Testing

/// The shared cases of a day row's third group (`rowThirdGroup`, `fixtures/core/rows/third-group.json`). The count only:
/// the rules that read them come with the app's row menu.
@Suite struct RowThirdGroupCaseTests {
  @Test func the_third_group_has_ten_shared_cases() throws {
    #expect(try Fixtures.thirdGroupCases().count == 10)
  }
}
