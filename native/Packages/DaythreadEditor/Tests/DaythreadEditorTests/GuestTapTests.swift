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

  private func todoRow(_ id: String, _ taskId: String, _ words: String, children: [Block] = []) -> Block {
    var props = JSONObject()
    props["taskId"] = .string(taskId)
    return Block(
      id: id, type: "task", props: props, content: .array(words.isEmpty ? [] : [run(words)]), children: children)
  }

  /// The page of `GuestPlaceTests`: a heading `TODO`, a to-do `t1` with `n1` nested under it, an empty to-do `t2`, a
  /// bullet `b1`, a heading `Notes`, the lines `p1`…`p<lines>`.
  private func dayBlocks(lines: Int = 40) -> [Block] {
    [
      block("h1", "heading", ["level": .number("1")], text: "TODO"),
      todoRow("t1", "k1", "Call Mom", children: [block("n1", "paragraph", text: "Ask about the card")]),
      todoRow("t2", "k2", ""),
      block("b1", "bulletListItem", text: "A bullet of his"),
      block("h2", "heading", ["level": .number("1")], text: "Notes"),
    ] + paragraphs(lines)
  }

  private func paragraphs(_ count: Int) -> [Block] {
    (1...count).map { block("p\($0)", "paragraph", text: "Line \($0)") }
  }

  private let dayTasks = [openTodo("k1"), openTodo("k2")]

  /// A fold's row after `b1`: `2 more open`, tapped as a whole.
  private func fold(
    _ disclosure: GuestRow.Disclosure? = .folded, tap: Bool = true, actions: [GuestRow.Action] = []
  ) -> GuestRow {
    GuestRow(
      id: "f1", place: .after(lineID: "b1"), kind: .line, words: "2 more open", detail: "", spokenKind: "",
      actions: actions, tap: tap ? GuestRow.Tap(id: "toggle", disclosure: disclosure) : nil)
  }

  private let add = GuestRow.Action(id: "add", symbol: "plus", label: "Add 2 more open", spokenName: "Add")

  extension OnScreen {
    /// A guest row tapped as a whole, its disclosure, and the list telling its host he typed (Task 4 of 1d.2b).
    @MainActor
    @Suite struct GuestTapTests {
      private func listed(_ screen: Screen) -> [String] {
        _ = screen.list
        return screen.controller.orderedItems.map {
          switch $0 {
          case .line(let id): id
          case .guest(let id): "guest:\(id)"
          }
        }
      }

      private func item(_ name: String, in screen: Screen) throws -> Int {
        try #require(listed(screen).firstIndex(of: name), "\(name) is not listed")
      }

      private func guestCell(_ id: String, in screen: Screen) throws -> GuestRowCell {
        try #require(try screen.cell(try item("guest:\(id)", in: screen)) as? GuestRowCell, "guest \(id) has no cell")
      }

      private func centre(of view: UIView, in cell: UIView) -> CGPoint {
        let frame = view.convert(view.bounds, to: cell)
        return CGPoint(x: frame.midX, y: frame.midY)
      }

      /// A touch at `point` in the cell, as the list takes it (`ListPress`): over a button it is the button's (a control
      /// keeps its touches from the list); elsewhere the list highlights the row only where it takes the press, and
      /// selects it when the finger lifts. A unit test cannot make a touch; this is what the list does with one. True
      /// when it was the row's.
      private func tap(_ cell: GuestRowCell, at point: CGPoint) -> Bool {
        guard let hit = cell.hitTest(point, with: nil),
          !sequence(first: hit, next: \.superview).prefix(while: { $0 !== cell }).contains(where: { $0 is UIControl })
        else { return false }
        return ListPress.press(cell) && ListPress.letGo(cell)
      }

      /// Where the middle of the words' first line is, in the cell.
      private func wordsFirstLineMiddle(_ cell: GuestRowCell) -> CGFloat {
        let words = cell.wordsLabel.convert(cell.wordsLabel.bounds, to: cell)
        return words.minY + (cell.wordsLabel.font?.lineHeight ?? 0) / 2
      }

      // MARK: the tap

      @Test func a_tap_on_the_row_reports_its_tap() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        var used: [String] = []
        var changes = 0
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        screen.controller.onChange = { _, _ in changes += 1 }
        screen.controller.setGuestRows([fold()])
        let line = try screen.focus(try item("p3", in: screen))
        let cell = try guestCell("f1", in: screen)
        #expect(cell.actionButtons.isEmpty, "no actions, no buttons")

        let words = centre(of: cell.wordsLabel, in: cell)
        let hit = try #require(cell.hitTest(words, with: nil))
        #expect(!(hit is UITextView) && !hit.canBecomeFirstResponder)
        #expect(tap(cell, at: words))
        _ = screen.list
        #expect(used == ["f1:toggle"])
        #expect(line.isFirstResponder, "a tap on the row took the keyboard from his line")
        #expect(screen.controller.focusedLine === line)
        #expect(changes == 0)

        // The list's rows are 44 points or more at every text size already (49 at the smallest, measured); a row with a
        // tap holds that itself, so a change of the list's own height cannot take it away.
        let small = try Screen.editing(dayBlocks(), tasks: dayTasks, category: .extraSmall)
        small.controller.setGuestRows([
          fold(),
          GuestRow(
            id: "g2", place: .after(lineID: "p1"), kind: .line, words: "2 more open", detail: "", spokenKind: "",
            actions: []),
        ])
        let tapped = try guestCell("f1", in: small)
        #expect(tapped.bounds.height >= 44, "the row with a tap is \(tapped.bounds.height) points tall")
        #expect(tapped.holdsTouchTargetHeight)
        #expect(!(try guestCell("g2", in: small)).holdsTouchTargetHeight, "a row with no tap holds no height")
      }

      @Test func a_tap_on_a_button_reports_only_the_button() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        screen.controller.setGuestRows([fold(actions: [add])])
        let cell = try guestCell("f1", in: screen)
        let button = try #require(cell.button(symbol: "plus"))
        let onButton = centre(of: button, in: cell)
        #expect(cell.hitTest(onButton, with: nil)?.isDescendant(of: button) == true)
        #expect(!tap(cell, at: onButton), "the row's tap began over its button")
        button.sendActions(for: .primaryActionTriggered)
        #expect(used == ["f1:add"])

        // Beside the button, the row's tap is still the row's.
        #expect(tap(cell, at: centre(of: cell.wordsLabel, in: cell)))
        #expect(used == ["f1:add", "f1:toggle"])
      }

      @Test func voiceover_activates_the_row_and_reads_its_state() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        screen.controller.setGuestRows([fold()])
        let cell = try guestCell("f1", in: screen)
        #expect(cell.isAccessibilityElement)
        #expect(cell.accessibilityTraits.contains(.button))
        #expect(cell.accessibilityLabel == "2 more open")
        #expect(cell.accessibilityExpandedStatus == .collapsed)
        #expect(cell.accessibilityActivate())
        #expect(used == ["f1:toggle"])

        screen.controller.setGuestRows([fold(.open)])
        let open = try guestCell("f1", in: screen)
        #expect(open.accessibilityExpandedStatus == .expanded)
        #expect(open.accessibilityTraits.contains(.button))

        // Without a tap, the row is no button.
        screen.controller.setGuestRows([fold(tap: false)])
        let plain = try guestCell("f1", in: screen)
        #expect(!plain.accessibilityTraits.contains(.button))
        #expect(plain.accessibilityExpandedStatus == .unsupported)
        #expect(!plain.accessibilityActivate())
        #expect(used == ["f1:toggle"])
      }

      @Test func the_chevron_is_drawn_and_turns_when_open() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        screen.controller.setGuestRows([fold()])
        let folded = try guestCell("f1", in: screen)
        folded.layoutIfNeeded()
        let chevron = try #require(folded.chevron, "no chevron for a disclosure")
        #expect(chevron.transform == .identity)
        let drawn = chevron.convert(chevron.bounds, to: folded)
        #expect(abs(drawn.midY - wordsFirstLineMiddle(folded)) <= 1, "the chevron's centre is at \(drawn.midY)")
        let words = folded.wordsLabel.convert(folded.wordsLabel.bounds, to: folded)
        #expect(words.maxX <= drawn.minX, "the words run under the chevron")
        #expect(drawn.maxX <= folded.bounds.maxX)

        screen.controller.setGuestRows([fold(.open)])
        let open = try guestCell("f1", in: screen)
        open.layoutIfNeeded()
        let turned = try #require(open.chevron)
        #expect(turned.transform == CGAffineTransform(rotationAngle: .pi / 2))

        screen.controller.setGuestRows([fold(nil)])
        #expect(try guestCell("f1", in: screen).chevron == nil, "a tap with no disclosure has no chevron")
        screen.controller.setGuestRows([fold(tap: false)])
        #expect(try guestCell("f1", in: screen).chevron == nil)
      }

      @Test func while_actions_are_held_a_tap_reports_nothing() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        screen.controller.setGuestRows([fold()])
        let cell = try guestCell("f1", in: screen)
        let words = centre(of: cell.wordsLabel, in: cell)

        screen.controller.pausesRowActions = true
        screen.window.layoutIfNeeded()
        #expect(try guestCell("f1", in: screen) === cell, "reconfigured in place")
        #expect(!tap(cell, at: words), "the row's tap began while held")
        cell.rowWasTapped()
        #expect(!cell.accessibilityActivate())
        #expect(cell.accessibilityTraits.contains(.notEnabled))
        #expect(used.isEmpty)

        screen.controller.pausesRowActions = false
        screen.window.layoutIfNeeded()
        #expect(!cell.accessibilityTraits.contains(.notEnabled))
        #expect(tap(cell, at: words))
        #expect(used == ["f1:toggle"])
      }

      @Test func an_empty_kind_word_is_left_out() {
        let guest = GuestRow(
          id: "g1", place: .after(lineID: nil), kind: .todo, words: "Fix the bike", detail: "Thu 11/19", spokenKind: "",
          actions: [])
        #expect(guest.spokenLabel == "Fix the bike, Thu 11/19")
        #expect(guest.tap == nil)
        let bare = GuestRow(
          id: "g2", place: .after(lineID: nil), kind: .line, words: "2 more open", detail: "", spokenKind: "",
          actions: [])
        #expect(bare.spokenLabel == "2 more open")
      }

      // MARK: he typed

      @Test func on_typed_is_called_for_each_way_he_types() throws {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks)
        var typed = 0
        screen.controller.onTyped = { typed += 1 }
        let line = try screen.focus(try item("p3", in: screen))
        _ = screen.list
        #expect(typed == 0, "putting the caret in a line is no typing")

        func once(_ name: String, _ body: () throws -> Void) rethrows {
          let before = typed
          try body()
          _ = screen.list
          #expect(typed == before + 1, "\(name): onTyped was called \(typed - before) times")
        }

        once("a character") { line.insertText("a") }
        once("a deletion") { line.deleteBackward() }
        once("marked text") { line.setMarkedText("j", selectedRange: NSRange(location: 1, length: 0)) }
        once("committed") { line.unmarkText() }
        #expect(try screen.words()[7] == "Line 3j")
        once("Return") { line.insertText("\n") }
        let made = try #require(screen.controller.focusedLine)
        #expect(made.rowID != "p3", "Return made no line")
        try once("Tab") { try screen.press(made, "\t") }
        try once("Shift-Tab") { try screen.press(made, "\t", .shift) }
        let leaving = try #require(screen.controller.focusedLine)
        try once("Down") { try screen.press(leaving, UIKeyCommand.inputDownArrow) }
        let p4 = try #require(screen.controller.focusedLine)
        #expect(p4.rowID == "p4")
        // Backspace at the start of p4 joins it into the paragraph above.
        p4.selectedRange = NSRange(location: 0, length: 0)
        let blocks = try screen.blocks().count
        once("a joining Backspace") { p4.deleteBackward() }
        let joined = try #require(screen.controller.focusedLine)
        #expect(try screen.blocks().count == blocks - 1, "the Backspace joined no lines")
        // Words with a line break come in through the delegate, are cleaned, and go in on the run loop's next turn.
        once("a paste that needs cleaning") {
          let offset = (joined.text as NSString).length
          #expect(
            joined.delegate?.textView?(joined, shouldChangeTextIn: NSRange(location: offset, length: 0), replacementText: "x\ny")
              == false)
          _ = screen.wait(0.2) { false }
        }
        #expect(joined.text.hasSuffix("x y"))

        func never(_ name: String, _ body: () throws -> Void) rethrows {
          let before = typed
          try body()
          _ = screen.wait(0.2) { false }
          #expect(typed == before, "\(name): onTyped was called \(typed - before) times")
        }

        try never("a merge") {
          var page = try screen.blocks()
          page[6] = block("p2", "paragraph", text: "Line 2, from elsewhere")
          let held = try #require(page.firstIndex { $0.id == joined.rowID })
          page[held] = block(page[held].id, "paragraph", text: "Rewritten elsewhere")
          screen.controller.replace(document: Document.write(page), in: try makeWorkspace(tasks: dayTasks))
        }
        #expect(try screen.words()[6] == "Line 2, from elsewhere")
        #expect(screen.controller.focusedLine?.text == "Rewritten elsewhere", "the merge did not rewrite his line")
        never("guests") { screen.controller.setGuestRows([fold()]) }
        // A tap on p5's words, as `GuestPlaceTests` puts it: the line takes the keyboard and the caret.
        let p5 = try screen.line(try item("p5", in: screen))
        never("a tap on p5's words") {
          #expect(p5.becomeFirstResponder())
          p5.selectedRange = NSRange(location: 2, length: 0)
        }
        // A selection by touch: the selection is set as the system sets it, through the text view's selection.
        never("a selection by touch") { p5.selectedRange = NSRange(location: 0, length: 4) }
        try never("a tap on the guest row") {
          let row = try guestCell("f1", in: screen)
          #expect(tap(row, at: centre(of: row.wordsLabel, in: row)))
        }

        // Words he composed, committed by something other than his input method: never typing.
        func composing() throws -> LineTextView {
          let line = try screen.focus(try item("p5", in: screen))
          once("marked text") { line.setMarkedText("k", selectedRange: NSRange(location: 1, length: 0)) }
          #expect(screen.controller.isComposing)
          return line
        }
        _ = try composing()
        never("commitComposition") { screen.controller.commitComposition() }
        let resigning = try composing()
        never("a resign") { _ = resigning.resignFirstResponder() }
        _ = try composing()
        try never("a tap under the last line") {
          let last = IndexPath(item: screen.controller.orderedItems.count - 1, section: 0)
          let end = try #require(screen.list.collectionViewLayout.layoutAttributesForItem(at: last)).frame.maxY
          let below = CGPoint(x: 100, y: end + 40)
          #expect(screen.controller.takesTapUnderTheLastLine(at: below))
          screen.controller.tapUnderTheLastLine(at: below)
        }
        _ = try composing()
        try never("edit of another page") {
          screen.controller.edit(page: try makePage(paragraphs(3), id: "other"), in: try makeWorkspace())
        }
        #expect(!screen.controller.isComposing)

        // A page only shown: its lines take no key.
        let shown = try makePage(paragraphs(3), id: "shown")
        screen.controller.show(page: shown, in: try makeWorkspace())
        let still = try screen.line(1)
        #expect(!still.isEditable)
        never("Return on a line not editable") { still.insertText("\n") }
      }

      /// The fast path of `GuestRowTests.typing_with_guests_takes_the_fast_path`, with `onTyped` set: it adds a call and
      /// nothing more.
      @Test func on_typed_adds_nothing_to_a_keystroke() throws {
        let screen = try Screen.editing(paragraphs(300))
        screen.controller.setGuestRows([
          GuestRow(
            id: "g1", place: .after(lineID: "p19"), kind: .line, words: "2 more open", detail: "", spokenKind: "",
            actions: [], tap: GuestRow.Tap(id: "toggle", disclosure: .folded))
        ])
        var typed = 0
        screen.controller.onTyped = { typed += 1 }
        let target = try item("p20", in: screen)
        screen.list.scrollToItem(at: IndexPath(item: target, section: 0), at: .centeredVertically, animated: false)
        let line = try screen.focus(target)
        #expect(line.rowID == "p20")
        _ = screen.wait(0.5) { false }
        let above = try guestCell("g1", in: screen)
        let snapshots = screen.controller.appliedSnapshots
        let redrawn = screen.controller.redrawnRows
        let redrawnGuests = screen.controller.redrawnGuests
        for index in 0..<50 {
          line.insertText(index % 5 == 0 ? " " : "x")
          screen.window.layoutIfNeeded()
        }
        #expect(typed == 50)
        #expect(screen.controller.appliedSnapshots == snapshots, "a keystroke applied a snapshot")
        #expect(screen.controller.redrawnRows == redrawn)
        #expect(screen.controller.redrawnGuests == redrawnGuests, "a guest was reconfigured")
        #expect(try guestCell("g1", in: screen) === above)
        #expect(line.isFirstResponder)
      }
    }
  }
#endif
