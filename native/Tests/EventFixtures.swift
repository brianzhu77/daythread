import DaythreadCore
import Foundation

/// The pages' events as `DayFactsActionTests` and `DayFactsViewTests` first wrote them, shared with the suites that read
/// the same events (`EventRowsScreenTests`).
enum EventFixtures {
  static func heading(_ id: String, _ words: String) -> String {
    #"{"id":"\#(id)","type":"heading","props":{"level":2},"content":[{"type":"text","text":"\#(words)","styles":{}}],"children":[]}"#
  }

  /// A bullet holding `words` then the chip, as an event is written on a page.
  static func event(_ id: String, _ words: String, _ chip: String) -> String {
    #"{"id":"\#(id)","type":"bulletListItem","props":{},"content":[{"type":"text","text":"\#(words)","styles":{}},\#(chip)],"children":[]}"#
  }

  static func trashed(_ page: JSONValue) -> JSONValue {
    var object = page.objectValue!
    object["trashedAt"] = .string("2026-11-26T08:00:00.000Z")
    object["trashId"] = .string("batch-1")
    return .object(object)
  }

  /// A page that is not a day's.
  static func document(_ id: String, _ title: String, _ lines: [String]) -> JSONValue {
    .object([
      "id": .string(id), "type": .string("document"), "date": .null, "title": .string(title),
      "document": .string("[\(lines.joined(separator: ","))]"),
    ])
  }
}
