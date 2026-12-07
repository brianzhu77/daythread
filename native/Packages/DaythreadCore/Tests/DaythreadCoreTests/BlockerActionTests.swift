import Foundation
import Testing

@testable import DaythreadCore

/// `link-tasks` as the web writes it, and the notice the server's receipt would say (`workspace.ts:1101`).
@Suite struct BlockerActionTests {
  private static func parse(_ text: String) -> Date? {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.date(from: text)
  }

  private static func strings(_ value: JSONValue?) -> [String] {
    (value?.arrayValue ?? []).compactMap(\.stringValue)
  }

  @Test func the_blocker_actions_have_seven_cases() throws {
    #expect(try Fixtures.blockerActionNames().count == 7)
  }

  @Test(arguments: try Fixtures.blockerActionNames())
  func link_tasks_is_the_web_action_of_every_shared_case(_ name: String) throws {
    let entry = try Fixtures.blockerActionCase(name)
    let sent = try #require(entry.action.objectValue, "action: \(name)")
    let at = try #require(Self.parse("2026-11-26T18:04:05.123Z"))
    let written = Command.linkTasks(
      taskId: entry.taskId, add: Self.strings(sent["add"]), remove: Self.strings(sent["remove"]), at: at)
    #expect(JSON.write(written) == JSON.write(entry.action), "action: \(name)")
  }

  @Test func the_notice_is_the_receipts_for_every_accepted_case() throws {
    var said: [String] = []
    for name in try Fixtures.blockerActionNames() {
      let entry = try Fixtures.blockerActionCase(name)
      guard let receipt = entry.receipt else { continue }
      let sent = try #require(entry.action.objectValue, "action: \(name)")
      let add = Self.strings(sent["add"])
      let addedTitle = add.count == 1 ? entry.before.tasks.first { $0.id == add[0] }?.title : nil
      let words = BlockerPicker.notice(
        BlockerPicker.Change(add: add, remove: Self.strings(sent["remove"])), addedTitle: addedTitle)
      #expect(words == receipt["message"]?.stringValue, "notice: \(name)")
      said.append(words)
    }
    #expect(
      said.sorted() == ["2 blockers taken off", "Blocked by Buy paint", "Blockers changed", "Unblocked", "Unblocked"])
  }

  @Test func a_blank_added_title_reads_blockers_changed() {
    #expect(BlockerPicker.notice(BlockerPicker.Change(add: ["a"], remove: []), addedTitle: "  ") == "Blockers changed")
    #expect(BlockerPicker.notice(BlockerPicker.Change(add: ["a"], remove: []), addedTitle: nil) == "Blockers changed")
    #expect(
      BlockerPicker.notice(BlockerPicker.Change(add: ["a"], remove: []), addedTitle: " Buy paint ")
        == "Blocked by Buy paint")
  }
}
