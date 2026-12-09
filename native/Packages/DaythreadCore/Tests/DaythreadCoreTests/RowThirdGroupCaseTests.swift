import Testing

@testable import DaythreadCore

/// The shared cases of a day row's third group (`rowThirdGroup`, `fixtures/core/rows/third-group.json`).
@Suite struct RowThirdGroupCaseTests {
  static let names = [
    "open", "repeats", "no-words", "no-words-repeats", "two-linked-one-done", "done", "cancelled", "set-aside",
    "past-day-open", "one-blocker-repeats", "only-whitespace", "only-a-no-break-space", "two-linked-one-deleted",
  ]

  @Test func the_third_group_has_thirteen_shared_cases() throws {
    #expect(try Fixtures.thirdGroupCases().count == 13)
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

  /// The day row's menu as `RowFacts.of` composes it: no menu where the web draws none; no item of the group where
  /// the web's `rowThirdGroup` is null; else the menu's last group is the case's, item for item.
  @Test(arguments: names) func every_shared_case_through_the_rows_facts(name: String) throws {
    let entry = try #require(try Fixtures.thirdGroupCases().first { $0["name"]?.stringValue == name })
    let workspace = try Fixtures.workspace(of: entry, name)
    let today = try #require(entry["today"]?.stringValue.flatMap(LocalDate.init))
    let pageId = try #require(entry["pageId"]?.stringValue)
    let blockId = try #require(entry["blockId"]?.stringValue)
    let found = try RowFactsTests.facts(workspace, page: pageId, block: blockId, today: today)
    let facts = try #require(found, "facts: \(name)")

    guard entry["menu"]?.boolValue == true else {
      #expect(facts.menu == nil, "no menu: \(name)")
      return
    }
    let menu = try #require(facts.menu, "a menu: \(name)")
    let items = menu.groups.flatMap(\.items) + menu.more
    guard let group = entry["group"]?.objectValue else {
      #expect(!items.contains { $0.action == .pickBlockers || $0.action == .editRepeat }, "no group: \(name)")
      return
    }
    let expected = try #require(group["items"]?.arrayValue).compactMap(\.objectValue)
    let last = try #require(menu.groups.last, "groups: \(name)")
    #expect(last.title == nil, "untitled: \(name)")
    #expect(last.items.map(\.title) == expected.map { $0["label"]?.stringValue ?? "?" }, "titles: \(name)")
    #expect(
      last.items.map(\.action)
        == expected.map { $0["intent"]?.stringValue == "blockers" ? RowAction.pickBlockers : .editRepeat },
      "actions: \(name)")
  }
}
