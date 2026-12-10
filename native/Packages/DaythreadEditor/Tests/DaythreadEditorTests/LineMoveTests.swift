#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// Three bullets, `a`, `b`, `c`.
  private func threeBullets() -> [Block] {
    ["a", "b", "c"].map { block($0, "bulletListItem", text: $0) }
  }

  /// What `onMoved` was told.
  private struct MoveTold {
    let label: String
    let before: String
    let after: String
  }

  /// A page on screen with what it tells its host: each report's document, each move told, and the order of the two.
  @MainActor
  private final class Told {
    let screen: Screen
    private(set) var reports: [String] = []
    private(set) var moves: [MoveTold] = []
    /// `report` and `moved`, in the order they came.
    private(set) var order: [String] = []

    init(_ screen: Screen) {
      self.screen = screen
      screen.controller.onChange = { [unowned self] document, _ in
        reports.append(document)
        order.append("report")
      }
      screen.controller.onMoved = { [unowned self] label, before, after in
        moves.append(MoveTold(label: label, before: before, after: after))
        order.append("moved")
      }
    }
  }

  extension OnScreen {
    /// The drop's path (Task 4 of 1f.1): the held lines moved in the page, drawn and saved as any edit, no caret
    /// placed, the host told; the refused drop (D93); and the move's Undo while the page is still the move's.
    @MainActor
    @Suite struct LineMoveTests {
      private func telling(_ blocks: [Block], tasks: [JSONValue] = []) throws -> Told {
        Told(try Screen.editing(blocks, tasks: tasks, width: 390, height: 844))
      }

      private func words(of document: String) -> [String] {
        Document.blocks(document).map { InlineContent($0.content).plain }
      }

      @Test func a_move_saves_the_page_once_with_the_line_moved() throws {
        let told = try telling(threeBullets())
        let landed = told.screen.controller.moveHeld(["c"], to: MoveTarget(id: "a", place: .before))
        #expect(landed == IndexPath(item: 0, section: 0))
        #expect(try told.screen.words() == ["c", "a", "b"])
        #expect(told.reports.count == 1)
        let saved = try #require(told.reports.first)
        #expect(words(of: saved) == ["c", "a", "b"])
        #expect(told.screen.controller.orderedItems == [.line("c"), .line("a"), .line("b")], "drawn as saved")
      }

      @Test func a_move_tells_the_host_its_words_and_both_pages() throws {
        let told = try telling(threeBullets())
        let stored = try #require(told.screen.controller.document)
        _ = told.screen.controller.moveHeld(["c"], to: MoveTarget(id: "a", place: .before))
        let saved = try #require(told.reports.first)
        #expect(told.moves.count == 1)
        let tellings = try #require(told.moves.first)
        #expect(tellings.label == "Moved 'c'")
        #expect(tellings.before.hasSameCodeUnits(as: stored))
        #expect(tellings.after.hasSameCodeUnits(as: saved))
        #expect(told.order == ["report", "moved"], "told after the move's report")
      }

      /// Review Focus 3: no path of the drop's brings the keyboard back.
      @Test func a_move_places_no_caret_and_leaves_the_keyboard_down() throws {
        let told = try telling(threeBullets())
        let screen = told.screen
        #expect(screen.controller.focusedLine == nil)
        #expect(!screen.holdsKeyboard)
        _ = screen.controller.moveHeld(["c"], to: MoveTarget(id: "a", place: .before))
        _ = screen.wait(1) { false }
        #expect(!screen.holdsKeyboard)
        #expect(screen.controller.focusedLine == nil)
      }

      @Test func a_heading_moves_with_its_section() throws {
        let told = try telling([
          block("good", "heading", ["level": .number("2")], text: "Good"), block("x", "paragraph", text: "x"),
          block("y", "paragraph", text: "y"), block("notes", "heading", ["level": .number("2")], text: "Notes"),
          block("z", "paragraph", text: "z"),
        ])
        let page = EditablePage(document: try #require(told.screen.controller.document), pageDate: nil)
        let section = try #require(page.held(by: "good"))
        #expect(section == ["good", "x", "y"])
        let landed = told.screen.controller.moveHeld(section, to: MoveTarget(id: "z", place: .after))
        #expect(landed == IndexPath(item: 2, section: 0))
        #expect(try told.screen.words() == ["Notes", "z", "Good", "x", "y"])
        #expect(told.reports.count == 1)
        #expect(told.moves.first?.label == "Moved 'Good'")
      }

      /// D93: what is held is no longer in the page; the drop is refused, nothing saved, nothing said.
      @Test func a_move_whose_held_lines_are_gone_is_refused_in_silence() throws {
        let told = try telling(threeBullets())
        let stored = try #require(told.screen.controller.document)
        #expect(told.screen.controller.moveHeld(["gone"], to: MoveTarget(id: "a", place: .before)) == nil)
        #expect(told.reports.isEmpty)
        #expect(told.moves.isEmpty)
        #expect(try told.screen.words() == ["a", "b", "c"])
        #expect(try #require(told.screen.controller.document).hasSameCodeUnits(as: stored))
      }

      @Test func a_move_onto_what_is_held_is_refused() throws {
        let told = try telling([
          block("p", "bulletListItem", text: "p", children: [block("p1", "bulletListItem", text: "p1")])
        ])
        #expect(told.screen.controller.moveHeld(["p"], to: MoveTarget(id: "p1", place: .before)) == nil)
        #expect(told.reports.isEmpty)
        #expect(told.moves.isEmpty)
      }

      /// Review Focus 5: a drop where the line already was writes nothing, and is accepted at its own row.
      @Test func a_move_that_changes_nothing_saves_nothing() throws {
        let told = try telling(threeBullets())
        let stored = try #require(told.screen.controller.document)
        let landed = told.screen.controller.moveHeld(["b"], to: MoveTarget(id: "a", place: .after))
        #expect(landed == IndexPath(item: 1, section: 0))
        #expect(told.reports.isEmpty)
        #expect(told.moves.isEmpty)
        #expect(try #require(told.screen.controller.document).hasSameCodeUnits(as: stored))
      }

      @Test func a_page_only_shown_moves_nothing() throws {
        let told = try telling(threeBullets())
        let controller = told.screen.controller
        controller.show(page: try makePage(threeBullets()), in: try makeWorkspace())
        #expect(controller.moveHeld(["c"], to: MoveTarget(id: "a", place: .before)) == nil)
        #expect(told.reports.isEmpty)
        #expect(told.moves.isEmpty)
        #expect(controller.orderedItems == [.line("a"), .line("b"), .line("c")])
      }

      /// Review of 1f.1, Important 3: a move is refused while an action is out, at the drop as at the lift. An action
      /// that went out while the line was held (a row's, or the host's pause) leaves the page as it is.
      @Test(arguments: ["a row's action", "the host's pause"])
      func a_drop_while_an_action_is_out_moves_nothing(_ action: String) throws {
        let told = try telling(threeBullets())
        let controller = told.screen.controller
        let stored = try #require(controller.document)
        controller.beginHold(["c"], lifting: .line("c"))
        if action == "a row's action" {
          controller.actingRow = "a"
        } else {
          controller.pausesRowActions = true
        }
        let rowA = try #require(told.screen.list.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))).frame

        #expect(controller.dropHeld(atY: rowA.minY + 5) == nil, "refused")

        #expect(try told.screen.words() == ["a", "b", "c"])
        #expect(try #require(controller.document).hasSameCodeUnits(as: stored))
        #expect(told.reports.isEmpty)
        #expect(told.moves.isEmpty)
        controller.endHold()
        #expect(controller.heldIDs.isEmpty, "the hold ends clean")
        #expect(controller.dropLine.isHidden)
      }

      /// The to-do row `t` as drawn now: its to-do, status and facts.
      private func todoOf(_ told: Told) throws -> (taskId: String, status: TodoTask.Status?, facts: RowFacts?) {
        let drawnRow = try #require(told.screen.controller.rowsByID["t"])
        guard case .todo(let taskId, let status, _, let facts) = drawnRow.kind else {
          throw NotATodo(kind: "\(drawnRow.kind)")
        }
        return (taskId, status, facts)
      }

      private struct NotATodo: Error { let kind: String }

      @Test func a_moved_to_do_keeps_its_row() throws {
        let today = "2026-11-26"
        let todoProps: JSONObject = ["taskId": .string("t1"), "role": .string("plan"), "planDate": .string(today)]
        let paintProps: JSONObject = ["taskId": .string("k-paint"), "role": .string("plan"), "planDate": .string(today)]
        var dueTomorrow = JSONObject()
        dueTomorrow["id"] = .string("t1")
        dueTomorrow["title"] = .string("Water the fern")
        dueTomorrow["status"] = .string("open")
        dueTomorrow["paused"] = .bool(false)
        dueTomorrow["deadlineOn"] = .string("2026-11-27")
        dueTomorrow["attentionOn"] = .null
        var paint = JSONObject()
        paint["id"] = .string("k-paint")
        paint["title"] = .string("Buy paint")
        paint["status"] = .string("open")
        paint["paused"] = .bool(false)
        let blockedByPaint: JSONValue = .object(["blockedId": .string("t1"), "blockerId": .string("k-paint")])
        let screen = try Screen.editing(
          [
            block("t", "task", todoProps, text: "t"), block("a", "paragraph", text: "a"),
            block("b", "paragraph", text: "b"), block("paint", "task", paintProps, text: "Buy paint"),
          ],
          tasks: [.object(dueTomorrow), .object(paint)], today: today, rest: [("links", .array([blockedByPaint]))])
        let told = Told(screen)
        let shownBefore = try todoOf(told)
        let factsBefore = try #require(shownBefore.facts)
        #expect(shownBefore.status == .open)
        #expect(!factsBefore.marks.isEmpty, "a status mark to keep: Due tomorrow")
        #expect(factsBefore.blockedBy == "Blocked by Buy paint")
        let symbolBefore = try #require(try screen.cell(0) as? TodoBlockCell).symbolName

        let landed = screen.controller.moveHeld(["t"], to: MoveTarget(id: "b", place: .after))
        #expect(landed == IndexPath(item: 2, section: 0))
        #expect(try screen.words() == ["a", "b", "t", "Buy paint"])
        let shownAfter = try todoOf(told)
        #expect(shownAfter.taskId == "t1")
        #expect(shownAfter.status == shownBefore.status, "its status")
        #expect(shownAfter.facts?.marks == factsBefore.marks, "its marks")
        #expect(shownAfter.facts?.blockedBy == factsBefore.blockedBy, "its Blocked by line")
        #expect(shownAfter.facts == factsBefore, "every fact of its row")
        #expect(try #require(try screen.cell(2) as? TodoBlockCell).symbolName == symbolBefore, "its circle")
        let saved = try #require(told.reports.first)
        let savedTodo = try #require(Document.blocks(saved).first { $0.id == "t" })
        #expect(savedTodo.type == "task")
        #expect(savedTodo.props == todoProps, "its to-do and its plan (role, plan day)")
      }

      /// A drop while he composes is refused in silence: a change held meanwhile would be merged from the page before
      /// the move when the composition ends, and the move lost on screen though saved.
      @Test func a_move_while_he_composes_is_refused() throws {
        let told = try telling(threeBullets())
        let screen = told.screen
        let stored = try #require(screen.controller.document)
        let composing = try screen.focus(0)
        composing.setMarkedText("jin", selectedRange: NSRange(location: 3, length: 0))
        #expect(screen.controller.isComposing)
        #expect(screen.controller.moveHeld(["c"], to: MoveTarget(id: "a", place: .before)) == nil)
        #expect(told.reports.isEmpty)
        #expect(told.moves.isEmpty)
        #expect(try #require(screen.controller.document).hasSameCodeUnits(as: stored))
        #expect(screen.controller.orderedItems == [.line("a"), .line("b"), .line("c")])
        #expect(screen.controller.isComposing)
        #expect(composing.markedTextRange != nil)
        #expect(composing.text == "ajin")
      }

      /// The controller's ruling: the Undo is refused while he composes (the day screen commits first, Task 10).
      @Test func undo_while_he_composes_is_refused() throws {
        let told = try telling(threeBullets())
        let screen = told.screen
        _ = screen.controller.moveHeld(["c"], to: MoveTarget(id: "a", place: .before))
        let tellings = try #require(told.moves.first)
        let composing = try screen.focus(1)
        composing.setMarkedText("jin", selectedRange: NSRange(location: 3, length: 0))
        #expect(screen.controller.isComposing)
        #expect(!screen.controller.restoreMove(to: tellings.before, ifStill: tellings.after))
        #expect(told.reports.count == 1)
        #expect(try #require(screen.controller.document).hasSameCodeUnits(as: tellings.after))
        #expect(screen.controller.orderedItems == [.line("c"), .line("a"), .line("b")])
        #expect(composing.markedTextRange != nil)
        #expect(composing.text == "ajin")
      }

      @Test func undo_of_a_move_puts_the_page_back_byte_for_byte() throws {
        let told = try telling(threeBullets())
        let screen = told.screen
        let stored = try #require(screen.controller.document)
        _ = screen.controller.moveHeld(["c"], to: MoveTarget(id: "a", place: .before))
        let tellings = try #require(told.moves.first)
        #expect(screen.controller.restoreMove(to: tellings.before, ifStill: tellings.after))
        #expect(told.reports.count == 2)
        #expect(try #require(told.reports.last).hasSameCodeUnits(as: stored))
        #expect(try screen.words() == ["a", "b", "c"])
        #expect(screen.controller.orderedItems == [.line("a"), .line("b"), .line("c")])
        #expect(told.moves.count == 1, "an Undo is not a move")
        _ = screen.wait(1) { false }
        #expect(screen.controller.focusedLine == nil)
        #expect(!screen.holdsKeyboard)
      }

      /// Review Focus 1: his words typed after the move are not put back over by its Undo.
      @Test func undo_after_an_edit_is_refused() throws {
        let told = try telling(threeBullets())
        let screen = told.screen
        _ = screen.controller.moveHeld(["c"], to: MoveTarget(id: "a", place: .before))
        let tellings = try #require(told.moves.first)
        try screen.focus(1).insertText("x")
        #expect(try screen.words() == ["c", "ax", "b"])
        #expect(told.reports.count == 2)
        #expect(!screen.controller.restoreMove(to: tellings.before, ifStill: tellings.after))
        #expect(try screen.words() == ["c", "ax", "b"])
        #expect(told.reports.count == 2)
      }

      /// Review Focus 1: a page changed from outside after the move is not put back over by its Undo.
      @Test func undo_after_a_change_from_outside_is_refused() throws {
        let told = try telling(threeBullets())
        let screen = told.screen
        _ = screen.controller.moveHeld(["c"], to: MoveTarget(id: "a", place: .before))
        let tellings = try #require(told.moves.first)
        let synced = Document.write(Document.blocks(tellings.after) + [block("d", "bulletListItem", text: "d")])
        screen.controller.replace(document: synced, in: try makeWorkspace())
        #expect(try screen.words() == ["c", "a", "b", "d"])
        #expect(!screen.controller.restoreMove(to: tellings.before, ifStill: tellings.after))
        #expect(try screen.words() == ["c", "a", "b", "d"])
        #expect(told.reports.count == 1)
      }
    }
  }
#endif
