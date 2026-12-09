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

  @Test func a_target_id_repeated_at_depth_moves_nothing() {
    let document = Lines.document(
      Lines.line("a", "A"), Lines.line("d", "D"), Lines.line("x", "X", children: [Lines.line("d", "Nested D")]))
    let page = Lines.editable(document)

    #expect(page.move(["a"], to: MoveTarget(id: "d", place: .before)) == nil)
    #expect(page.document.hasSameCodeUnits(as: document))
  }

  @Test func a_held_id_repeated_at_depth_moves_nothing() {
    let document = Lines.document(
      Lines.line("a", "A"), Lines.line("d", "D"), Lines.line("x", "X", children: [Lines.line("d", "Nested D")]))
    let page = Lines.editable(document)

    #expect(page.move(["d"], to: MoveTarget(id: "a", place: .before)) == nil)
    #expect(page.held(by: "d") == nil)
    #expect(page.document.hasSameCodeUnits(as: document))
  }

  @Test func a_target_id_compares_by_code_units() {
    let composed = "\u{00E9}"
    let decomposed = "e\u{0301}"
    let page = Lines.editable(Lines.document(Lines.line(composed, "Accent"), Lines.line("b", "B")))

    #expect(page.move(["b"], to: MoveTarget(id: decomposed, place: .before)) == nil)
    #expect(page.move(["b"], to: MoveTarget(id: composed, place: .before)) != nil)
  }

  @Test func a_moved_block_is_written_as_it_was_read() throws {
    let props = #"{"taskId":"t1","role":"plan","plannedOn":"2026-12-09","extra":{"k":[1,2.50,"z"]}}"#
    let document = Lines.document(
      Lines.line("a", "A"),
      Lines.block("t", "task", props: props, words: [Lines.run("Water")], children: [Lines.line("c", "Child")]),
      Lines.block("img", "image", props: #"{"url":"u","caption":""}"#))
    let before = Document.blocks(document)

    let moved = try #require(Lines.editable(document).move(["t", "img"], to: MoveTarget(id: "a", place: .before)))

    let written = { (block: Block) in JSON.write(block.value) }
    #expect(moved.blocks.map(\.id) == ["t", "img", "a"])
    #expect(written(moved.blocks[0]) == written(before[1]))
    #expect(written(moved.blocks[1]) == written(before[2]))
    #expect(written(moved.blocks[2]) == written(before[0]))
    #expect(moved.document == "[" + [before[1], before[2], before[0]].map(written).joined(separator: ",") + "]")
  }

  // `moveInTree` strips a held node whole (`line-move.ts:15`, it does not look inside what it took), so a descendant
  // named beside its held ancestor goes with it once; a held node nested under a kept one is found by the recursion at
  // line 16, and `held` collects in document order (the walk of lines 14-16), not in the order `moving` names them.
  @Test func an_ancestor_held_with_its_descendant_moves_once() throws {
    let page = Lines.editable(
      Lines.document(
        Lines.line("a", "A"), Lines.line("b", "B", children: [Lines.line("b1", "B1"), Lines.line("b2", "B2")]),
        Lines.line("c", "C")))

    let moved = try #require(page.move(["b1", "b"], to: MoveTarget(id: "c", place: .after)))

    #expect(Lines.outline(moved) == ["a paragraph 'A'", "c paragraph 'C'", "b paragraph 'B'", "  b1 paragraph 'B1'", "  b2 paragraph 'B2'"])
  }

  @Test func held_ids_at_two_depths_land_in_document_order() throws {
    let page = Lines.editable(
      Lines.document(
        Lines.line("a", "A"), Lines.line("b", "B", children: [Lines.line("b1", "B1"), Lines.line("b2", "B2")]),
        Lines.line("c", "C")))

    let moved = try #require(page.move(["b2", "a"], to: MoveTarget(id: "c", place: .before)))

    #expect(Lines.outline(moved) == ["b paragraph 'B'", "  b1 paragraph 'B1'", "a paragraph 'A'", "b2 paragraph 'B2'", "c paragraph 'C'"])
  }

  @Test func ids_compare_by_code_units() {
    let composed = "\u{00E9}"
    let decomposed = "e\u{0301}"
    let page = Lines.editable(Lines.document(Lines.line(composed, "Accent"), Lines.line("b", "B")))

    #expect(page.held(by: decomposed) == nil)
    #expect(page.held(by: composed) == [composed])
  }
}
