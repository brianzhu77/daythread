import Testing

@testable import DaythreadCore

/// The `/` list's items the app makes, held to the web's shared cases (`fixtures/core/lists/slash.json`).
@Suite struct SlashListCaseTests {
  private struct Words: Equatable {
    var title: String
    var aliases: [String]
  }

  private static func caseNames() throws -> [String] {
    try Fixtures.slashCases().compactMap { $0["name"]?.stringValue }
  }

  private static func theCase(_ name: String) throws -> JSONObject {
    try #require(try Fixtures.slashCases().first { $0["name"]?.stringValue == name }, "case: \(name)")
  }

  private static func words(of entry: JSONObject) throws -> [Words] {
    try #require(entry["items"]?.arrayValue).compactMap(\.objectValue).map { item in
      Words(
        title: try #require(item["title"]?.stringValue),
        aliases: try #require(item["aliases"]?.arrayValue).compactMap(\.stringValue))
    }
  }

  private static let theNine = Set(SlashList.all.map(\.title))

  @Test(arguments: try SlashListCaseTests.caseNames())
  func every_slash_case_lists_the_web_s_items_the_app_makes(_ name: String) throws {
    let entry = try Self.theCase(name)
    let query = try #require(entry["query"]?.stringValue)
    let wanted = try Self.words(of: entry).filter { Self.theNine.contains($0.title) }
    let listed = SlashList.items(query: query).map { Words(title: $0.title, aliases: $0.aliases) }
    #expect(listed == wanted)
  }

  @Test func the_nine_are_the_web_s_with_their_aliases() throws {
    let everything = try Self.words(of: try Self.theCase("everything"))
    let wanted = everything.filter { Self.theNine.contains($0.title) }
    #expect(wanted.count == 9)
    #expect(SlashList.all.map { Words(title: $0.title, aliases: $0.aliases) } == wanted)
  }

  @Test func each_item_makes_its_kind() {
    let made: [(String, NewBlock.Kind)] = SlashList.all.map { ($0.title, $0.kind) }
    let wanted: [(String, NewBlock.Kind)] = [
      ("Task", .todo), ("Bullet List", .bullet), ("Heading 2", .heading(level: 2)),
      ("Heading 1", .heading(level: 1)), ("Heading 3", .heading(level: 3)), ("Quote", .quote),
      ("Numbered List", .numbered(start: nil)), ("Body", .paragraph), ("Separator", .divider),
    ]
    #expect(made.map(\.0) == wanted.map(\.0))
    #expect(made.map(\.1) == wanted.map(\.1))
  }

  @Test func the_query_is_not_trimmed() throws {
    let entry = try Self.theCase("a-space")
    #expect(try #require(entry["query"]?.stringValue) == " ")
    let wanted = try Self.words(of: entry).map(\.title).filter { Self.theNine.contains($0) }
    #expect(SlashList.items(query: " ").map(\.title) == wanted)
    #expect(!wanted.isEmpty)
  }
}
