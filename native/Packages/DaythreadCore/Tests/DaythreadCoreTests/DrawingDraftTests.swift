import Testing

@testable import DaythreadCore

/// What `Workspace.drawing(draft:of:)` makes of a draft's to-do rows: pinned so that a change of its cost cannot
/// change its answers. These pass before and after such a change.
@Suite struct DrawingDraftTests {
  private static let day = "2026-11-26"

  private func row(_ id: String, taskId: String, words: String) -> String {
    let content = words.isEmpty ? "[]" : #"[{"type":"text","text":"\#(words)","styles":{}}]"#
    return
      #"{"id":"\#(id)","type":"task","props":{"taskId":"\#(taskId)","role":"plan","planDate":"\#(Self.day)"},"content":\#(content),"children":[]}"#
  }

  private func draft(_ rows: String...) -> String { "[" + rows.joined(separator: ",") + "]" }

  private func workspace(tasks: [JSONValue] = [], rest: [(String, JSONValue)] = []) throws -> Workspace {
    try TestWorkspace.make(pages: [TestWorkspace.day(Self.day, rows: [])], tasks: tasks, rest: rest)
  }

  private var pageId: String { "day:\(Self.day)" }

  @Test func a_row_with_words_and_no_to_do_makes_one_open_to_do() throws {
    let base = try workspace(tasks: [TestWorkspace.task("old")])
    let drawn = base.drawing(draft: draft(row("a", taskId: "new", words: "Water the plants")), of: pageId)
    #expect(drawn.tasks.count == 2)
    #expect(drawn.task("new")?.status == .open)
    #expect(drawn.task("new")?.title == "Water the plants")
  }

  @Test func two_rows_with_one_task_id_make_one_to_do() throws {
    let drawn = try workspace().drawing(
      draft: draft(row("a", taskId: "new", words: "First"), row("b", taskId: "new", words: "Second")), of: pageId)
    #expect(drawn.tasks.count == 1)
    #expect(drawn.task("new")?.title == "First")
  }

  @Test func ids_are_compared_by_code_units_so_a_canonically_equal_id_makes_a_new_to_do() throws {
    let precomposed = "caf\u{00E9}"
    let decomposed = "cafe\u{0301}"
    let drawn = try workspace(tasks: [TestWorkspace.task(precomposed)]).drawing(
      draft: draft(row("a", taskId: decomposed, words: "Another")), of: pageId)
    #expect(drawn.tasks.count == 2)
    #expect(drawn.tasks.last?.id.unicodeScalars.map(\.value) == decomposed.unicodeScalars.map(\.value))
  }

  @Test func a_row_whose_to_do_was_deleted_makes_none() throws {
    let base = try workspace(rest: [("deletedTasks", .array([.object(["id": .string("gone")])]))])
    let drawn = base.drawing(draft: draft(row("a", taskId: "gone", words: "Back")), of: pageId)
    #expect(drawn.tasks.isEmpty)
  }

  @Test func a_blank_row_makes_none() throws {
    let drawn = try workspace().drawing(
      draft: draft(row("a", taskId: "x", words: ""), row("b", taskId: "y", words: "   ")), of: pageId)
    #expect(drawn.tasks.isEmpty)
  }

  @Test func the_to_dos_made_keep_the_rows_order() throws {
    let drawn = try workspace(tasks: [TestWorkspace.task("old")]).drawing(
      draft: draft(
        row("a", taskId: "c", words: "C"), row("b", taskId: "old", words: "Old"), row("c", taskId: "a", words: "A"),
        row("d", taskId: "b", words: "B")),
      of: pageId)
    #expect(drawn.tasks.map(\.id) == ["old", "c", "a", "b"])
  }
}
