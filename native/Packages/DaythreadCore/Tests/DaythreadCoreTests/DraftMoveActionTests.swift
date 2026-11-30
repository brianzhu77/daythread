import Testing

@testable import DaythreadCore

@Suite struct DraftMoveActionTests {
  static func cases() throws -> [DraftActionCase] {
    let names = try Fixtures.draftMoveNames()
    #expect(names.count == 11)
    return try names.map(Fixtures.draftActionCase)
  }

  @Test func the_commands_are_written_as_the_web_writes_them() throws {
    for entry in try Self.cases() {
      let object = try #require(entry.action.objectValue, "\(entry.name)")
      let built: JSONValue
      switch entry.type {
      case "snooze-draft":
        built = Command.snoozeDraft(
          ticket: try DraftActionTests.ticket(of: entry.action), pageId: entry.pageId,
          date: try #require(entry.date, "date: \(entry.name)"), today: entry.today)
      case "move-draft":
        built = Command.moveDraft(
          pageId: entry.pageId, itemId: try #require(object["itemId"]?.stringValue, "\(entry.name)"),
          date: try #require(entry.date, "date: \(entry.name)"), today: entry.today)
      case "undo":
        built = Command.undo(
          targetOperationId: try #require(object["targetOperationId"]?.stringValue, "\(entry.name)"))
      default:
        Issue.record("a command this suite does not know: \(entry.name)")
        continue
      }
      #expect(JSON.write(built) == JSON.write(entry.action), "command: \(entry.name)")
      if let then = entry.then {
        let reopen = Command.reopenDraft(try DraftActionTests.ticket(of: then.action), pageId: entry.pageId)
        #expect(JSON.write(reopen) == JSON.write(then.action), "then: \(entry.name)")
      }
    }
  }

  @Test func the_moved_count_is_read_from_the_answer() throws {
    var read = 0
    for entry in try Self.cases() where entry.type == "snooze-draft" && entry.refusal == nil {
      read += 1
      let ticket = try DraftActionTests.ticket(of: entry.action)
      let date = try #require(entry.date)
      let moved = try #require(entry.moved)
      let left = try #require(entry.left)
      let index = TodoIndex(entry.after)
      let count = DraftMove.moved(ticket, to: date, by: "cmd-\(entry.name)", in: index.dayDraft(of: entry.pageId))
      #expect(count == moved.count, "moved: \(entry.name)")
      #expect(DraftMove.left(ticket: ticket, moved: count) == left, "left: \(entry.name)")
      #expect(DraftMove.movedNotice(moved: count, date: date, left: left) == entry.notice, "notice: \(entry.name)")
    }
    #expect(read == 3)
    let some = try Fixtures.draftActionCase("snooze-some-changed")
    let ticket = try DraftActionTests.ticket(of: some.action)
    let draft = TodoIndex(some.after).dayDraft(of: some.pageId)
    let date = try #require(some.date)
    #expect(DraftMove.moved(ticket, to: date, by: "cmd-snooze-some-changed", in: draft) == 1)
    #expect(DraftMove.moved(ticket, to: date, by: "another-operation", in: draft) == 0)
    #expect(DraftMove.moved(ticket, to: date, by: "cmd-snooze-some-changed", in: nil) == 0)
    #expect(some.notice == "Moved to Mon, Nov 30 · 1 changed elsewhere")
  }

  @Test func a_done_move_says_moved_to_the_long_form() throws {
    let move = try Fixtures.draftActionCase("move-one")
    let date = try #require(move.date)
    #expect(DraftMove.movedNotice(moved: 1, date: date, left: 0) == move.notice)
    #expect(move.notice == "Moved to Sat, Nov 28")
  }

  @Test func each_refusal_reads_as_the_webs_words() throws {
    var refused = 0
    for entry in try Self.cases() {
      guard let refusal = entry.refusal else { continue }
      refused += 1
      #expect(DraftMove.refusal(refusal) == entry.notice, "refusal: \(entry.name)")
    }
    #expect(refused == 5)
    #expect(DraftMove.refusal("No draft for this day") == DraftMove.notMovedElsewhere)
    #expect(DraftMove.refusal("Not a day page") == DraftMove.notMovedElsewhere)
    #expect(DraftMove.refusal("Cannot undo after later changes; current values kept") == nil)
  }

  @Test func the_answer_takes_the_suggestion_out_of_the_view() throws {
    for entry in try Self.cases() {
      let before = try DraftActionTests.shown(entry.before, entry.pageId)
      let after = try DraftActionTests.shown(entry.after, entry.pageId)
      if entry.refusal != nil {
        #expect(before == after, "a refusal changes nothing: \(entry.name)")
        continue
      }
      switch entry.name {
      case "move-one":
        #expect(before.contains("i1"), "offered before: \(entry.name)")
        #expect(!after.contains("i1"), "gone after: \(entry.name)")
      case "undo-a-move":
        #expect(!before.contains("i1"), "moved is hidden before: \(entry.name)")
        #expect(after.contains("i1"), "the undone move is shown again: \(entry.name)")
      case "undo-a-snooze-then-reopen":
        let then = try #require(entry.then)
        #expect(!before.contains("i1") && !after.contains("i1"), "still skipped after the undo: \(entry.name)")
        #expect(try DraftActionTests.shown(then.after, entry.pageId).contains("i1"), "reopened: \(entry.name)")
      default:
        // A snooze moves what a skip already set aside.
        #expect(!before.contains("i1") && !after.contains("i1"), "skipped already: \(entry.name)")
      }
    }
  }
}
