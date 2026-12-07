import Testing

@testable import DaythreadCore

/// The shared cases of a day row's third group (`rowThirdGroup`, `fixtures/core/rows/third-group.json`).
@Suite struct RowThirdGroupCaseTests {
  static let names = [
    "open", "repeats", "no-words", "no-words-repeats", "two-linked-one-done", "done", "cancelled", "set-aside",
    "past-day-open", "one-blocker-repeats",
  ]

  @Test func the_third_group_has_ten_shared_cases() throws {
    #expect(try Fixtures.thirdGroupCases().count == 10)
    #expect(try Fixtures.thirdGroupCases().compactMap { $0["name"]?.stringValue } == Self.names)
  }

  @Test(arguments: names) func the_labels_make_every_shared_cases_group(name: String) throws {
    let entry = try #require(try Fixtures.thirdGroupCases().first { $0["name"]?.stringValue == name })
    let workspace = try Fixtures.workspace(of: entry, name)
    let today = try #require(entry["today"]?.stringValue.flatMap(LocalDate.init))
    let pageId = try #require(entry["pageId"]?.stringValue)
    let blockId = try #require(entry["blockId"]?.stringValue)
    let found = try RowFactsTests.facts(workspace, page: pageId, block: blockId, today: today)
    let facts = try #require(found, "facts: \(name)")

    guard entry["menu"]?.boolValue == true, let group = entry["group"]?.objectValue else { return }
    let expected = try #require(group["items"]?.arrayValue).compactMap(\.objectValue).map { item in
      RowMenu.Item(
        title: item["label"]?.stringValue ?? "?",
        action: item["intent"]?.stringValue == "blockers" ? .pickBlockers : .editRepeat, destructive: false)
    }
    let built = RowMenu.thirdGroup(blockedByLabel: facts.blockedByLabel, repeatLabel: facts.repeatLabel)
    #expect(built.items == expected, "items: \(name)")
    #expect(built.title == nil)
  }
}
