import Testing

@testable import DaythreadCore

/// Moving a line in a page: what the shared cases cannot say (the props kept, the stored string kept, a repeated id,
/// the rows removed one at a time, an unreadable page, ids by code units).
@Suite struct LineMoveTests {
  @Test func a_moved_to_do_keeps_its_task_id_and_role() throws {
    let props = #"{"taskId":"t1","role":"plan","plannedOn":"2026-12-09"}"#
    let document = Lines.document(
      Lines.line("t", "task", props: props, "Water the fern"), Lines.line("h", "heading", props: #"{"level":2}"#, "Plan"))
    let before = try #require(Document.blocks(document).first?.props)

    let moved = try #require(Lines.editable(document).move(["t"], to: MoveTarget(id: "h", place: .after)))

    #expect(Lines.outline(moved) == ["h heading 'Plan'", "t task 'Water the fern'"])
    #expect(try #require(moved.blocks.last).props == before)
  }

  @Test func a_move_that_changes_nothing_keeps_the_stored_string() throws {
    let stored = "[ \(Lines.line("a", "One")), \(Lines.line("b", "Two")) ]"
    #expect(Document.write(Document.blocks(stored)) != stored)

    let moved = try #require(Lines.editable(stored).move(["b"], to: MoveTarget(id: "a", place: .after)))

    #expect(moved.document.hasSameCodeUnits(as: stored))
  }

  @Test func a_repeated_target_id_moves_nothing() {
    let page = Lines.editable(
      Lines.document(Lines.line("a", "A"), Lines.line("d", "D1"), Lines.line("x", "X"), Lines.line("d", "D2")))

    #expect(page.move(["x"], to: MoveTarget(id: "d", place: .before)) == nil)
    #expect(page.move(["d"], to: MoveTarget(id: "a", place: .before)) == nil)
    #expect(page.held(by: "d") == nil)
  }

  @Test func a_move_keeps_the_rows_removed_one_at_a_time() throws {
    var page = Lines.editable(Lines.document(Lines.line("a", "A"), Lines.line("b", "B")))
    page.carryRemovedRows(["gone"])

    let moved = try #require(page.move(["b"], to: MoveTarget(id: "a", place: .before)))

    #expect(moved.singleDeleteIds == ["gone"])
  }

  @Test func an_unreadable_page_moves_and_holds_nothing() {
    let page = EditablePage(document: "not json", pageDate: nil)

    #expect(page.move(["a"], to: MoveTarget(id: "b", place: .before)) == nil)
    #expect(page.held(by: "a") == nil)
  }

  @Test func ids_compare_by_code_units() {
    let composed = "\u{00E9}"
    let decomposed = "e\u{0301}"
    let page = Lines.editable(Lines.document(Lines.line(composed, "Accent"), Lines.line("b", "B")))

    #expect(page.held(by: decomposed) == nil)
    #expect(page.held(by: composed) == [composed])
  }
}
