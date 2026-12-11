import Testing

@testable import DaythreadCore

/// The `@` list's rows, held to the web's shared cases (`fixtures/core/lists/at.json`, the web's `dateItems`).
@Suite struct DateListCaseTests {
  /// One row as both sides can say it: a date row's badge or the hint's subtext is its `detail`.
  private struct Row: Equatable {
    var kind: String
    var title: String
    var detail: String
    var reading: DateReading?
  }

  private static func day(_ value: JSONValue?, _ what: String) throws -> LocalDate {
    try #require(value?.stringValue.flatMap { LocalDate($0) }, "\(what)")
  }

  private static func expectedRow(_ value: JSONValue, _ name: String) throws -> Row {
    let object = try #require(value.objectValue, "item: \(name)")
    let kind = try #require(object["kind"]?.stringValue, "kind: \(name)")
    let title = try #require(object["title"]?.stringValue, "title: \(name)")
    if kind == "hint" {
      return Row(
        kind: kind, title: title, detail: try #require(object["subtext"]?.stringValue, "subtext: \(name)"),
        reading: nil)
    }
    let fields = try #require(object["reading"]?.objectValue, "reading: \(name)")
    let theReading = DateReading(
      date: try Self.day(fields["date"], "reading.date: \(name)"),
      time: fields["time"]?.stringValue,
      used: try #require(fields["used"]?.intValue, "reading.used: \(name)"))
    return Row(
      kind: kind, title: title, detail: try #require(object["badge"]?.stringValue, "badge: \(name)"),
      reading: theReading)
  }

  private static func shownRow(_ item: DateList.Item) -> Row {
    switch item {
    case .date(let title, let badge, let shown):
      Row(kind: "date", title: title, detail: badge, reading: shown)
    case .hint:
      Row(kind: "hint", title: DateList.hintTitle, detail: DateList.hintSubtext, reading: nil)
    }
  }

  @Test(arguments: try Fixtures.atCases())
  func every_at_case_lists_the_web_s_rows(entry: JSONObject) throws {
    let name = try #require(entry["name"]?.stringValue)
    let query = try #require(entry["query"]?.stringValue, "query: \(name)")
    let today = try Self.day(entry["today"], "today: \(name)")
    let pageDate = entry["pageDate"]?.stringValue.flatMap { LocalDate($0) }
    let composing = try #require(entry["composing"]?.boolValue as Bool?, "composing: \(name)")

    let listed = DateList.items(query: query, today: today, pageDate: pageDate, composing: composing)

    if entry["items"] == .null {
      #expect(listed == nil, "\(name)")
    } else {
      let wanted = try #require(entry["items"]?.arrayValue, "items: \(name)").map { try Self.expectedRow($0, name) }
      #expect(listed?.map(Self.shownRow) == wanted, "\(name)")
    }
  }
}
