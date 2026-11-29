#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  private func openTodo(_ id: String) -> JSONValue {
    var object = JSONObject()
    object["id"] = .string(id)
    object["title"] = .string("A to-do")
    object["status"] = .string("open")
    object["paused"] = .bool(false)
    object["deadlineOn"] = .null
    object["attentionOn"] = .null
    return .object(object)
  }

  private func todoRow(_ id: String, _ taskId: String, _ content: [JSONValue], children: [Block] = []) -> Block {
    var props = JSONObject()
    props["taskId"] = .string(taskId)
    return Block(id: id, type: "task", props: props, content: .array(content), children: children)
  }

  private func todoRow(_ id: String, _ taskId: String, _ words: String, children: [Block] = []) -> Block {
    todoRow(id, taskId, words.isEmpty ? [] : [run(words)], children: children)
  }

  /// The page of `GuestRowTests`: a heading `TODO`, a to-do `t1` with `n1` nested under it, an empty to-do `t2`, a
  /// bullet `b1`, a heading `Notes`, the lines `p1`…`p<lines>`; with `emptyLast`, an empty paragraph `e1` after them.
  private func dayBlocks(lines: Int = 40, emptyLast: Bool = false, t2: Block = todoRow("t2", "k2", "")) -> [Block] {
    var blocks = [
      block("h1", "heading", ["level": .number("1")], text: "TODO"),
      todoRow("t1", "k1", "Call Mom", children: [block("n1", "paragraph", text: "Ask about the card")]),
      t2,
      block("b1", "bulletListItem", text: "A bullet of his"),
      block("h2", "heading", ["level": .number("1")], text: "Notes"),
    ]
    blocks += (1...lines).map { block("p\($0)", "paragraph", text: "Line \($0)") }
    if emptyLast { blocks.append(Block(id: "e1", type: "paragraph", props: JSONObject(), content: .array([]))) }
    return blocks
  }

  private let dayTasks = [openTodo("k1"), openTodo("k2")]

  /// A to-do guest in the place of line `lineID`, with the two actions a suggestion has.
  private func guest(replacing lineID: String, id: String = "g1", words: String = "Book the flights") -> GuestRow {
    GuestRow(
      id: id, place: .replacing(lineID: lineID), kind: .todo, words: words, detail: "Thu 11/19",
      spokenKind: "Suggestion",
      actions: [
        GuestRow.Action(id: "apply", symbol: "checkmark", label: "Apply \(words)", spokenName: "Apply"),
        GuestRow.Action(id: "skip", symbol: "xmark", label: "Skip \(words)", spokenName: "Skip"),
      ])
  }

  extension OnScreen {
    /// A guest drawn in the place of an empty line, and the caret's rules around it (§13; Task 3 of 1d.2b): no word of
    /// his is ever hidden, and the line he is in is never taken out.
    @MainActor
    @Suite struct GuestPlaceTests {
      private func listed(_ screen: Screen) -> [String] {
        _ = screen.list
        return screen.controller.orderedItems.map {
          switch $0 {
          case .line(let id): id
          case .guest(let id): "guest:\(id)"
          }
        }
      }

      /// The first items of the list, as far as `b1`.
      private func head(_ screen: Screen) -> [String] {
        let items = listed(screen)
        guard let b1 = items.firstIndex(of: "b1") else { return items }
        return Array(items.prefix(through: b1))
      }

      private func item(_ name: String, in screen: Screen) throws -> Int {
        try #require(listed(screen).firstIndex(of: name), "\(name) is not listed")
      }

      private func lineView(_ id: String, in screen: Screen) throws -> LineTextView {
        try screen.line(try item(id, in: screen))
      }

      private func drawnY(of view: UIView, in list: UICollectionView) -> CGFloat {
        let viewY = (view.layer.presentation() ?? view.layer).frame.minY
        let listY = (list.layer.presentation() ?? list.layer).bounds.minY
        return viewY - listY
      }

      private func worstDeviation(of view: UIView, in list: UICollectionView, from y: CGFloat, for seconds: TimeInterval)
        -> CGFloat
      {
        var worst: CGFloat = 0
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
          RunLoop.current.run(until: Date().addingTimeInterval(1.0 / 120))
          let deviation = drawnY(of: view, in: list) - y
          if abs(deviation) > abs(worst) { worst = deviation }
        }
        return worst
      }

      /// Lets the run loop turn, 1/120 s at a time, until the draw deferred after the caret left a line a guest names has
      /// run once more than `count` times, or 2 s pass: "the next turn" comes late on a loaded machine, so the test waits
      /// for the draw itself, not for a fixed time. `sample` is called after each turn, so a place drawn meanwhile is
      /// seen. True when it ran.
      private func waitForTheDeferredDraw(
        in screen: Screen, after count: Int, sampling sample: () -> Void = {}
      ) -> Bool {
        let end = Date().addingTimeInterval(2)
        while screen.controller.deferredHidingDraws <= count, Date() < end {
          RunLoop.current.run(until: Date().addingTimeInterval(1.0 / 120))
          sample()
        }
        return screen.controller.deferredHidingDraws == count + 1
      }

      /// The day's page with the caret in the empty `t2`, scrolled so `t2` is at the top of what the list shows (the
      /// list can then move down to keep a line below it), the keyboard up, and `g1` given in `t2`'s place.
      private func keptInT2() throws -> (screen: Screen, line: LineTextView, watch: KeyboardWatch) {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        let watch = KeyboardWatch(screen)
        let list = screen.list
        list.scrollToItem(at: IndexPath(item: try item("t2", in: screen), section: 0), at: .top, animated: false)
        let line = try screen.focus(try item("t2", in: screen))
        #expect(screen.wait { list.contentInset.bottom > 100 }, "the keyboard did not come up")
        _ = screen.wait(1) { false }
        screen.controller.setGuestRows([guest(replacing: "t2")])
        _ = screen.wait(0.5) { false }
        #expect(line.rowID == "t2")
        #expect(line.isFirstResponder)
        #expect(head(screen) == ["h1", "t1", "n1", "t2", "guest:g1", "b1"])
        return (screen, line, watch)
      }

      // MARK: where it is drawn

      @Test func a_guest_in_the_place_of_an_empty_line_is_drawn_there() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        var changes = 0
        screen.controller.onChange = { _, _ in changes += 1 }
        let document = screen.controller.document
        screen.controller.setGuestRows([guest(replacing: "t2")])
        #expect(head(screen) == ["h1", "t1", "n1", "guest:g1", "b1"])
        #expect(listed(screen).count == 4 + 1 + 1 + 40)
        #expect(screen.controller.hiddenLines == ["t2"])
        #expect(screen.controller.document == document)
        #expect(try screen.blocks().map(\.id).contains("t2"), "t2 is still a line of the page")
        #expect(changes == 0)
      }

      @Test func a_line_with_words_or_nested_rows_is_never_taken_out() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        screen.controller.setGuestRows([guest(replacing: "t1")])
        #expect(head(screen) == ["h1", "t1", "n1", "guest:g1", "t2", "b1"])
        #expect(screen.controller.hiddenLines.isEmpty)

        screen.controller.setGuestRows([guest(replacing: "p3")])
        let items = listed(screen)
        #expect(items[try item("p3", in: screen) + 1] == "guest:g1")
        #expect(screen.controller.hiddenLines.isEmpty)

        // An inline item and no characters: still his.
        let chip: JSONValue = .object(["type": .string("mention"), "props": .object([:])])
        screen.controller.replace(
          document: Document.write(dayBlocks(t2: todoRow("t2", "k2", [chip]))), in: try makeWorkspace(tasks: dayTasks),
          guests: [guest(replacing: "t2")])
        #expect(head(screen) == ["h1", "t1", "n1", "t2", "guest:g1", "b1"])
        #expect(screen.controller.hiddenLines.isEmpty)
      }

      @Test func the_line_he_is_in_is_never_taken_out() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        let watch = KeyboardWatch(screen)
        let line = try screen.focus(try item("t2", in: screen))
        #expect(screen.wait { screen.list.contentInset.bottom > 100 }, "the keyboard did not come up")
        let cell = try #require(line.superview)

        screen.controller.setGuestRows([guest(replacing: "t2")])
        #expect(head(screen) == ["h1", "t1", "n1", "t2", "guest:g1", "b1"])
        #expect(screen.controller.hiddenLines.isEmpty)
        _ = screen.wait(0.5) { false }
        #expect(line.isFirstResponder)
        #expect(line.superview === cell, "the line's cell changed")
        #expect(watch.droppedWhileTyping == 0, "the keyboard went down")
      }

      // MARK: the caret leaves it

      @Test(arguments: ["tap", "down"])
      func when_the_caret_leaves_the_line_it_is_taken_out_on_the_next_turn(by way: String) throws {
        let (screen, line, watch) = try keptInT2()
        let list = screen.list
        let deferred = screen.controller.deferredHidingDraws
        let target: LineTextView
        if way == "tap" {
          target = try lineView("p5", in: screen)
          #expect(target.becomeFirstResponder())
          target.selectedRange = NSRange(location: 2, length: 0)
        } else {
          try screen.press(line, UIKeyCommand.inputDownArrow)
          target = try #require(screen.controller.focusedLine)
          #expect(target.rowID == "b1")
        }
        let cell = try #require(target.superview)
        let before = drawnY(of: cell, in: list)
        #expect(screen.controller.orderedItems.contains(.line("t2")), "taken out inside the resign")
        #expect(screen.controller.hiddenLines.isEmpty)

        var first: CGFloat = 0
        let ran = waitForTheDeferredDraw(in: screen, after: deferred) {
          let deviation = drawnY(of: cell, in: list) - before
          if abs(deviation) > abs(first) { first = deviation }
        }
        #expect(ran, "the deferred draw did not run")
        #expect(screen.controller.hiddenLines == ["t2"])
        let worst = worstDeviation(of: cell, in: list, from: before, for: 0.6)

        #expect(head(screen) == ["h1", "t1", "n1", "guest:g1", "b1"])
        #expect(abs(first) < 0.5 && abs(worst) < 0.5, "the line was drawn \(first), \(worst) points away")
        #expect(target.isFirstResponder)
        #expect(target.superview === cell, "the line's cell changed")
        #expect(screen.controller.appliedAnimated.last == false)
        #expect(watch.droppedWhileTyping == 0, "the keyboard went down")
      }

      /// At the top of the list (the usual day page) the list cannot move to make up for the line taken out above the
      /// one he moved to: that line goes up by the removed row's height and no more, in one update, keeping its cell and
      /// the keyboard. Whether to animate it is judged on the real screen.
      @Test func at_the_top_of_the_list_the_line_he_moved_to_goes_up_by_the_removed_row() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        let watch = KeyboardWatch(screen)
        let list = screen.list
        let line = try screen.focus(try item("t2", in: screen))
        #expect(screen.wait { list.contentInset.bottom > 100 }, "the keyboard did not come up")
        _ = screen.wait(1) { false }
        screen.controller.setGuestRows([guest(replacing: "t2")])
        _ = screen.wait(0.5) { false }
        let top = -list.adjustedContentInset.top
        #expect(abs(list.contentOffset.y - top) < 0.5, "the list is at its top")
        let removed = try #require(line.superview).frame.height
        let snapshots = screen.controller.appliedSnapshots
        let deferred = screen.controller.deferredHidingDraws

        let target = try lineView("p2", in: screen)
        #expect(target.becomeFirstResponder())
        let cell = try #require(target.superview)
        let before = drawnY(of: cell, in: list)
        var highest: CGFloat = 0
        var lowest: CGFloat = 0
        // Sampled from the moment he moved, through the deferred draw and 0.6 s after it.
        func sample() {
          let moved = drawnY(of: cell, in: list) - before
          highest = min(highest, moved)
          lowest = max(lowest, moved)
        }
        #expect(waitForTheDeferredDraw(in: screen, after: deferred, sampling: sample), "the deferred draw did not run")
        #expect(screen.controller.hiddenLines == ["t2"])
        let end = Date().addingTimeInterval(0.6)
        while Date() < end {
          RunLoop.current.run(until: Date().addingTimeInterval(1.0 / 120))
          sample()
        }
        let moved = drawnY(of: cell, in: list) - before

        #expect(abs(moved + removed) < 0.5, "moved \(moved), the removed row was \(removed) tall")
        #expect(highest > -removed - 0.5 && lowest < 0.5, "drawn between \(highest) and \(lowest)")
        #expect(screen.controller.appliedSnapshots == snapshots + 1)
        #expect(screen.controller.appliedAnimated.last == false)
        #expect(target.isFirstResponder)
        #expect(target.superview === cell, "the line's cell changed")
        #expect(watch.droppedWhileTyping == 0, "the keyboard went down")
      }

      @Test func when_the_keyboard_goes_down_the_line_is_taken_out_with_an_animation() throws {
        let (screen, line, _) = try keptInT2()
        let deferred = screen.controller.deferredHidingDraws
        #expect(line.resignFirstResponder())
        #expect(screen.controller.orderedItems.contains(.line("t2")), "taken out inside the resign")
        #expect(waitForTheDeferredDraw(in: screen, after: deferred), "the deferred draw did not run")
        #expect(screen.controller.hiddenLines == ["t2"])
        #expect(head(screen) == ["h1", "t1", "n1", "guest:g1", "b1"])
        #expect(screen.controller.appliedAnimated.last == true)
      }

      @Test func up_and_down_pass_a_hidden_line() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        screen.controller.setGuestRows([guest(replacing: "t2")])
        let nested = try screen.focus(try item("n1", in: screen))
        #expect(try screen.takesKey(nested, UIKeyCommand.inputDownArrow))
        try screen.press(nested, UIKeyCommand.inputDownArrow)
        let bullet = try #require(screen.controller.focusedLine)
        #expect(bullet.rowID == "b1")
        #expect(try screen.takesKey(bullet, UIKeyCommand.inputUpArrow))
        try screen.press(bullet, UIKeyCommand.inputUpArrow)
        #expect(screen.controller.focusedLine?.rowID == "n1")
        #expect(screen.controller.hiddenLines == ["t2"])
      }

      // MARK: the caret put in it

      @Test func a_tap_under_a_hidden_last_line_lists_it_and_puts_the_caret_in_it() throws {
        let screen = try Screen.editing(dayBlocks(lines: 3, emptyLast: true), tasks: dayTasks)
        screen.controller.setGuestRows([guest(replacing: "e1")])
        #expect(listed(screen).suffix(2) == ["p3", "guest:g1"])
        #expect(screen.controller.hiddenLines == ["e1"])
        let document = screen.controller.document
        let last = try #require(screen.list.cellForItem(at: IndexPath(item: listed(screen).count - 1, section: 0)))
        let below = CGPoint(x: 100, y: last.frame.maxY + 40)
        #expect(screen.controller.takesTapUnderTheLastLine(at: below))

        screen.controller.tapUnderTheLastLine(at: below)
        #expect(listed(screen).suffix(3) == ["p3", "e1", "guest:g1"])
        #expect(screen.controller.focusedLine?.rowID == "e1")
        #expect(screen.controller.hiddenLines.isEmpty)
        #expect(screen.controller.document == document, "a paragraph was made")
      }

      /// Backspace at the start of the bullet under the hidden `t2` makes it a paragraph where it is: no join, and `t2`
      /// stays out of the list.
      @Test func backspace_at_the_start_of_a_bullet_below_a_hidden_line_makes_it_a_paragraph_in_place() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        screen.controller.setGuestRows([guest(replacing: "t2")])
        var expected = EditablePage(document: try #require(screen.controller.document), pageDate: nil)
        _ = expected.press(.backspace, at: EditablePage.Caret(block: "b1", offset: 0))

        let line = try screen.focus(try item("b1", in: screen), at: 0)
        line.deleteBackward()
        _ = screen.wait(0.3) { false }

        #expect(screen.controller.document == expected.document)
        #expect(screen.controller.focusedLine?.rowID == "b1")
        #expect(head(screen) == ["h1", "t1", "n1", "guest:g1", "b1"])
        #expect(screen.controller.hiddenLines == ["t2"])
      }

      /// The day's page with `q1` right under the empty `t2`, `g1` in `t2`'s place, the caret at the start of `q1` and
      /// the keyboard up; and what the page itself makes of Backspace there.
      private func backspaceUnderT2(_ q1: Block, tasks: [JSONValue] = dayTasks) throws
        -> (screen: Screen, line: LineTextView, watch: KeyboardWatch, expected: String)
      {
        var blocks = dayBlocks()
        blocks.insert(q1, at: 3)
        let screen = try Screen.editing(blocks, tasks: tasks)
        let watch = KeyboardWatch(screen)
        screen.controller.setGuestRows([guest(replacing: "t2")])
        #expect(head(screen) == ["h1", "t1", "n1", "guest:g1", "q1", "b1"])
        var expected = EditablePage(document: try #require(screen.controller.document), pageDate: nil)
        _ = expected.press(.backspace, at: EditablePage.Caret(block: "q1", offset: 0))
        let line = try screen.focus(try item("q1", in: screen), at: 0)
        #expect(screen.wait { screen.list.contentInset.bottom > 100 }, "the keyboard did not come up")
        _ = screen.wait(0.5) { false }
        return (screen, line, watch, expected.document)
      }

      @Test func backspace_joining_words_into_a_hidden_line_lists_it_with_the_caret_in_it() throws {
        let (screen, line, watch, expected) = try backspaceUnderT2(block("q1", "paragraph", text: "Some words"))
        line.deleteBackward()
        _ = screen.wait(0.5) { false }

        #expect(screen.controller.document == expected)
        #expect(try screen.blocks().first { $0.id == "t2" }.map { InlineContent($0.content).plain } == "Some words")
        let caret = try #require(screen.controller.focusedLine, "no line holds the caret")
        #expect(caret.rowID == "t2")
        #expect(caret.selectedRange.location == 0)
        #expect(screen.controller.orderedItems.contains(.line("t2")))
        #expect(head(screen) == ["h1", "t1", "n1", "t2", "guest:g1", "b1"])
        #expect(screen.controller.hiddenLines.isEmpty)
        #expect(watch.droppedWhileTyping == 0, "the keyboard went down")
      }

      @Test(arguments: ["task", "paragraph"])
      func backspace_removing_an_empty_line_under_a_hidden_line_puts_the_caret_in_it_listed_again(kind: String) throws
      {
        let q1 = kind == "task" ? todoRow("q1", "k3", "") : block("q1", "paragraph", text: "")
        let (screen, line, watch, expected) = try backspaceUnderT2(q1, tasks: dayTasks + [openTodo("k3")])
        let snapshots = screen.controller.appliedSnapshots
        line.deleteBackward()
        _ = screen.wait(0.5) { false }

        #expect(screen.controller.document == expected)
        #expect(screen.controller.appliedSnapshots == snapshots + 1, "the caret's line was listed in a draw of its own")
        let caret = try #require(screen.controller.focusedLine, "no line holds the caret")
        #expect(caret.rowID == "t2")
        #expect(caret.selectedRange.location == 0)
        #expect(head(screen) == ["h1", "t1", "n1", "t2", "guest:g1", "b1"])
        #expect(screen.controller.hiddenLines.isEmpty)
        #expect(watch.droppedWhileTyping == 0, "the keyboard went down")
      }

      /// A paragraph under a hidden empty paragraph moves up into its place (the page's own rule): the hidden line
      /// leaves the document, its guest is drawn nowhere until the host hands guests again, and nothing else on the
      /// screen moves but by that one row.
      @Test func backspace_under_a_hidden_empty_paragraph_takes_it_out_of_the_page() throws {
        let blocks =
          [block("p1", "paragraph", text: "Line 1"), block("p2", "paragraph", text: "Line 2"),
           Block(id: "e0", type: "paragraph", props: JSONObject(), content: .array([])),
           block("q1", "paragraph", text: "Words under it")]
          + (3...8).map { block("p\($0)", "paragraph", text: "Line \($0)") }
        let screen = try Screen.editing(blocks)
        let watch = KeyboardWatch(screen)
        screen.controller.setGuestRows([guest(replacing: "e0")])
        #expect(Array(listed(screen).prefix(4)) == ["p1", "p2", "guest:g1", "q1"])
        var expected = EditablePage(document: try #require(screen.controller.document), pageDate: nil)
        _ = expected.press(.backspace, at: EditablePage.Caret(block: "q1", offset: 0))
        let list = screen.list
        let line = try screen.focus(try item("q1", in: screen), at: 0)
        #expect(screen.wait { list.contentInset.bottom > 100 }, "the keyboard did not come up")
        _ = screen.wait(0.5) { false }
        let cell = try #require(line.superview)
        let above = try #require(try lineView("p2", in: screen).superview)
        let guestHeight = try screen.cell(try item("guest:g1", in: screen)).frame.height
        let lineY = drawnY(of: cell, in: list)
        let aboveY = drawnY(of: above, in: list)
        let snapshots = screen.controller.appliedSnapshots

        line.deleteBackward()
        _ = screen.wait(0.6) { false }

        #expect(screen.controller.document == expected.document)
        #expect(try !screen.blocks().contains { $0.id == "e0" })
        #expect(listed(screen) == ["p1", "p2", "q1", "p3", "p4", "p5", "p6", "p7", "p8"])
        #expect(screen.controller.hiddenLines.isEmpty)
        #expect(screen.controller.appliedSnapshots == snapshots + 1)
        #expect(line.isFirstResponder)
        #expect(line.superview === cell, "the line's cell changed")
        #expect(line.selectedRange.location == 0)
        #expect(abs(drawnY(of: above, in: list) - aboveY) < 0.5, "a row above moved")
        #expect(abs(drawnY(of: cell, in: list) - lineY + guestHeight) < 0.5, "his line moved by more than the guest")
        #expect(watch.droppedWhileTyping == 0, "the keyboard went down")

        // The host hands guests again.
        screen.controller.setGuestRows([guest(replacing: "e0"), guest(replacing: "p2", id: "g2")])
        #expect(Array(listed(screen).prefix(4)) == ["p1", "p2", "guest:g2", "q1"])
      }

      /// A guest placed after a line that a guest is in the place of is drawn in that line's place too, in the order
      /// the guests are given.
      @Test(arguments: [false, true])
      func a_guest_after_a_hidden_line_is_drawn_in_its_place_in_guest_order(afterFirst: Bool) throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        let after = GuestRow(
          id: "g2", place: .after(lineID: "t2"), kind: .line, words: "After t2", detail: "", spokenKind: "Suggestion",
          actions: [])
        let replacing = guest(replacing: "t2")
        screen.controller.setGuestRows(afterFirst ? [after, replacing] : [replacing, after])
        #expect(
          head(screen)
            == (afterFirst
              ? ["h1", "t1", "n1", "guest:g2", "guest:g1", "b1"] : ["h1", "t1", "n1", "guest:g1", "guest:g2", "b1"]))
        #expect(screen.controller.hiddenLines == ["t2"])
      }

      // MARK: changes from outside

      @Test func a_merge_that_writes_words_into_the_hidden_line_lists_it_again() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        screen.controller.setGuestRows([guest(replacing: "t2")])
        #expect(screen.controller.hiddenLines == ["t2"])
        let snapshots = screen.controller.appliedSnapshots
        screen.controller.replace(
          document: Document.write(dayBlocks(t2: todoRow("t2", "k2", "Buy milk"))),
          in: try makeWorkspace(tasks: dayTasks), guests: [guest(replacing: "t2")])
        #expect(screen.controller.appliedSnapshots == snapshots + 1)
        #expect(head(screen) == ["h1", "t1", "n1", "t2", "guest:g1", "b1"])
        #expect(screen.controller.hiddenLines.isEmpty)
        #expect(try lineView("t2", in: screen).text == "Buy milk")
      }

      @Test func a_merge_that_removes_the_hidden_line_draws_the_guest_nowhere() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        screen.controller.setGuestRows([guest(replacing: "t2")])
        let without = dayBlocks().filter { $0.id != "t2" }
        screen.controller.replace(document: Document.write(without), in: try makeWorkspace(tasks: dayTasks))
        #expect(!listed(screen).contains("guest:g1"))
        #expect(head(screen) == ["h1", "t1", "n1", "b1"])
        #expect(screen.controller.hiddenLines.isEmpty)
      }

      @Test func the_guest_and_its_line_swap_in_one_update() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        screen.controller.setGuestRows([guest(replacing: "t2")])
        let snapshots = screen.controller.appliedSnapshots
        screen.controller.replace(
          document: Document.write(dayBlocks(t2: todoRow("t2", "k2", "Book the flights"))),
          in: try makeWorkspace(tasks: dayTasks), guests: [])
        #expect(screen.controller.appliedSnapshots == snapshots + 1)
        #expect(head(screen) == ["h1", "t1", "n1", "t2", "b1"])
        #expect(!screen.controller.redrawnRows.contains("t2"), "inserted, not reconfigured")
        #expect(try lineView("t2", in: screen).text == "Book the flights")
      }

      @Test func a_guest_leaving_lists_its_line_again_where_it_was() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        screen.controller.setGuestRows([guest(replacing: "t2")])
        screen.controller.setGuestRows([])
        #expect(head(screen) == ["h1", "t1", "n1", "t2", "b1"])
        #expect(screen.controller.hiddenLines.isEmpty)
      }

      @Test func a_leaving_rows_successor_passes_a_hidden_line() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        screen.controller.setGuestRows([guest(replacing: "t2")])
        let watch = KeyboardWatch(screen)
        let line = try screen.focus(try item("b1", in: screen))
        #expect(screen.wait { screen.list.contentInset.bottom > 100 }, "the keyboard did not come up")
        #expect(line.rowID == "b1")

        let without = dayBlocks().filter { $0.id != "b1" }
        screen.controller.replace(document: Document.write(without), in: try makeWorkspace(tasks: dayTasks))
        _ = screen.wait(0.5) { false }

        let caret = try #require(screen.controller.focusedLine, "no line holds the caret")
        #expect(caret.rowID == "n1")
        #expect(caret.selectedRange.location == ("Ask about the card" as NSString).length)
        #expect(screen.controller.hiddenLines == ["t2"])
        #expect(watch.droppedWhileTyping == 0, "the keyboard went down")
      }

      // MARK: his words in the kept line

      @Test func a_composition_in_the_kept_line_is_never_disturbed() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        let line = try screen.focus(try item("t2", in: screen))
        _ = screen.wait(0.5) { false }
        let cell = try #require(line.superview)
        for step in ["j", "jin"] {
          line.setMarkedText(step, selectedRange: NSRange(location: (step as NSString).length, length: 0))
        }
        #expect(screen.controller.isComposing)

        for guests in [
          [guest(replacing: "t2")], [guest(replacing: "t2", words: "Changed words")], [], [guest(replacing: "t2")],
        ] {
          screen.controller.setGuestRows(guests)
          _ = screen.wait(0.3) { false }
          #expect(!screen.controller.redrawnRows.contains("t2"), "his row was redrawn")
          #expect(screen.controller.orderedItems.contains(.line("t2")))
          #expect(line.superview === cell, "the line's cell changed")
          #expect(line.markedTextRange != nil, "the composition ended")
          #expect(line.text == "jin")
          #expect(line.isFirstResponder)
        }

        line.setMarkedText("今", selectedRange: NSRange(location: 1, length: 0))
        line.unmarkText()
        _ = screen.wait(0.2) { false }
        #expect(try #require(screen.controller.document).contains("今"))
        let deferred = screen.controller.deferredHidingDraws
        #expect(try lineView("p5", in: screen).becomeFirstResponder())
        // The deferred draw runs, and leaves `t2`, which now holds words, listed.
        #expect(waitForTheDeferredDraw(in: screen, after: deferred), "the deferred draw did not run")
        #expect(head(screen) == ["h1", "t1", "n1", "t2", "guest:g1", "b1"])
        #expect(screen.controller.hiddenLines.isEmpty)
      }

      @Test func typing_in_the_kept_line_keeps_it_listed_after_the_caret_leaves() throws {
        let (screen, line, _) = try keptInT2()
        let snapshots = screen.controller.appliedSnapshots
        line.insertText("x")
        screen.window.layoutIfNeeded()
        #expect(screen.controller.appliedSnapshots == snapshots, "a keystroke applied a snapshot")

        let deferred = screen.controller.deferredHidingDraws
        #expect(try lineView("p5", in: screen).becomeFirstResponder())
        // The deferred draw runs, and leaves `t2`, which now holds words, listed.
        #expect(waitForTheDeferredDraw(in: screen, after: deferred), "the deferred draw did not run")
        #expect(head(screen) == ["h1", "t1", "n1", "t2", "guest:g1", "b1"])
        #expect(screen.controller.hiddenLines.isEmpty)
        #expect(try lineView("t2", in: screen).text == "x")
      }

      /// Fifty keystrokes in `p20` of a 300-line page, a guest in `t2`'s place above it: the path that redraws nothing,
      /// as without guests (`GuestRowTests.typing_with_guests_takes_the_fast_path`).
      @Test func typing_with_a_hidden_line_takes_the_fast_path() throws {
        let screen = try Screen.editing(dayBlocks(lines: 300), tasks: dayTasks)
        screen.controller.setGuestRows([guest(replacing: "t2")])
        #expect(screen.controller.hiddenLines == ["t2"])
        let target = try item("p20", in: screen)
        screen.list.scrollToItem(at: IndexPath(item: target, section: 0), at: .centeredVertically, animated: false)
        let line = try screen.focus(target)
        #expect(line.rowID == "p20")
        _ = screen.wait(0.5) { false }
        let snapshots = screen.controller.appliedSnapshots
        let redrawn = screen.controller.redrawnRows
        let redrawnGuests = screen.controller.redrawnGuests
        for index in 0..<50 {
          line.insertText(index % 5 == 0 ? " " : "x")
          screen.window.layoutIfNeeded()
        }
        #expect(screen.controller.appliedSnapshots == snapshots, "a keystroke applied a snapshot")
        #expect(screen.controller.redrawnRows == redrawn)
        #expect(screen.controller.redrawnGuests == redrawnGuests, "a guest was reconfigured")
        #expect(screen.controller.hiddenLines == ["t2"])
        #expect(line.isFirstResponder)
      }

      // MARK: elsewhere

      /// The list's cells in their order, as VoiceOver goes through a list: the guest's right after `n1`'s, and none
      /// for `t2`. (The real VoiceOver order is not read here: a unit test has no VoiceOver.)
      @Test func voiceover_passes_a_hidden_line() throws {
        let screen = try Screen.editing(dayBlocks(lines: 3), tasks: dayTasks)
        screen.controller.setGuestRows([guest(replacing: "t2")])
        let list = screen.list
        let cells = (0..<screen.controller.itemCount).compactMap { list.cellForItem(at: IndexPath(item: $0, section: 0)) }
        #expect(cells.count == screen.controller.itemCount)
        let lines = cells.map { ($0 as? LineBlockCell)?.line.rowID }
        let n1 = try #require(lines.firstIndex(of: "n1"))
        let next = try #require(cells[n1 + 1] as? GuestRowCell)
        #expect(next.accessibilityLabel == "Suggestion, Book the flights, Thu 11/19")
        #expect(!lines.contains("t2"))
        let sorted = cells.sorted { $0.frame.minY < $1.frame.minY }
        #expect(sorted.map(ObjectIdentifier.init) == cells.map(ObjectIdentifier.init), "the cells are drawn in order")
      }

      @Test func scrolling_to_a_hidden_line_answers_false() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        screen.controller.setGuestRows([guest(replacing: "t2")])
        let offset = screen.list.contentOffset
        #expect(!screen.controller.scroll(toRow: "t2", animated: false))
        #expect(screen.list.contentOffset == offset)
        #expect(screen.controller.scroll(toRow: "p30", animated: false))
      }

      @Test func leaving_the_page_cancels_the_relist() throws {
        let (screen, _, _) = try keptInT2()
        let deferred = screen.controller.deferredHidingDraws
        let other = try makePage(dayBlocks(), id: "other")
        screen.controller.edit(page: other, in: try makeWorkspace(tasks: dayTasks), guests: [guest(replacing: "t2")])
        #expect(screen.controller.hiddenLines == ["t2"])
        let snapshots = screen.controller.appliedSnapshots
        defer { #expect(screen.controller.deferredHidingDraws == deferred, "the old page's deferred draw ran") }
        // Nothing to wait for: the deferred draw must not come. 0.3 s is long past the next turn, though a short wait
        // cannot prove a negative on a slow machine; the caret-leaves tests show the same draw does come when asked.
        _ = screen.wait(0.3) { false }
        #expect(screen.controller.appliedSnapshots == snapshots)
        #expect(screen.controller.focusedLine == nil)
      }

      @Test func a_page_only_shown_hides_the_line_too() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        screen.controller.show(
          page: try makePage(dayBlocks()), in: try makeWorkspace(tasks: dayTasks), guests: [guest(replacing: "t2")])
        #expect(head(screen) == ["h1", "t1", "n1", "guest:g1", "b1"])
        #expect(screen.controller.hiddenLines == ["t2"])
      }
    }
  }
#endif
