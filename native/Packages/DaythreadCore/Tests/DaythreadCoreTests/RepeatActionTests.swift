import Foundation
import Testing

@testable import DaythreadCore

@Suite struct RepeatActionTests {
  /// The server stored the slot's own weekday alone as no weekdays, and said so in its words: the notice the app
  /// builds for an answer with no receipt names the rule as sent, so it is not compared here.
  private static let storedAsNone = "weekdays-of-the-slots-day-alone-stored-as-none"

  private static func parse(_ text: String) -> Date? {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.date(from: text)
  }

  @Test func the_commands_are_written_as_the_web_writes_them() throws {
    let names = try Fixtures.repeatActionNames()
    #expect(names.count == 5)
    for name in names {
      let entry = try Fixtures.repeatActionCase(name)
      let given = try #require(entry.action.objectValue?["repeat"], "repeat: \(name)")
      let sent = try #require(RepeatEditor.Sent(given), "sent: \(name)")
      let at = try #require(Self.parse(entry.at), "at: \(name)")
      let written = Command.setTodoRepeat(taskId: entry.taskId, repeat: sent, today: entry.today, at: at)
      #expect(JSON.write(written) == JSON.write(entry.action), "action: \(name)")

      guard let receipt = entry.receipt else {
        #expect(entry.refusal == "Reopen it first", "refusal: \(name)")
        #expect(entry.after.revision == entry.before.revision, "after: \(name)")
        continue
      }
      if name == Self.storedAsNone {
        let records = try #require(entry.after.rest["todoRepeats"]?.arrayValue, "records: \(name)")
        let stored = try #require(records.first?.objectValue, "record: \(name)")
        #expect(stored["weekdays"] == nil, "weekdays: \(name)")
      } else {
        #expect(RepeatEditor.notice(sent) == receipt["message"]?.stringValue, "notice: \(name)")
      }
      let marker = try #require(entry.after.undoMarker, "undo: \(name)")
      #expect(marker.operationId == "cmd-\(name)", "marker: \(name)")
      #expect(marker.revision == entry.after.revision, "revision: \(name)")
    }
  }

  @Test func off_is_written_as_null() throws {
    let at = try #require(Self.parse("2026-11-26T18:04:05.123Z"))
    let today = try #require(LocalDate("2026-11-26"))
    let written = Command.setTodoRepeat(taskId: "t", repeat: .off, today: today, at: at)
    #expect(
      JSON.write(written)
        == #"{"type":"set-todo-repeat","taskId":"t","repeat":null,"today":"2026-11-26","at":"2026-11-26T18:04:05.123Z"}"#
    )
    #expect(RepeatEditor.Sent(.null) == .off)
    #expect(RepeatEditor.Sent(.string("week")) == nil)
  }
}
