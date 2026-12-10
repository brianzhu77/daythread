#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// The day the to-do rows are drawn on.
  private let gripDay = "2026-11-26"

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

  /// A reference row (no plan day): an open one shows `Plan for today`.
  private func referenceRow(_ id: String, _ taskId: String, _ words: String) -> Block {
    var props = JSONObject()
    props["taskId"] = .string(taskId)
    props["role"] = .string("reference")
    return block(id, "task", props, text: words)
  }

  /// A date chip, which makes the line's first-line midline read from its laid-out text.
  private let gripChip: JSONValue = .object([
    "type": .string("dateMention"),
    "props": .object(["eventId": .string("e"), "date": .string("2026-10-22"), "time": .string("")]),
  ])

  /// Equal but for the last bits of a sum of points.
  private func near(_ one: CGFloat, _ other: CGFloat) -> Bool { abs(one - other) < 0.001 }

  /// How a line's words are laid out: where each of its lines starts, by character.
  private func lineStarts(of words: LineTextView) throws -> [Int] {
    let manager = try #require(words.textLayoutManager, "the line has no text layout manager")
    var starts: [Int] = []
    manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: [.ensuresLayout]) { fragment in
      let base = manager.offset(from: manager.documentRange.location, to: fragment.rangeInElement.location)
      for lineFragment in fragment.textLineFragments { starts.append(base + lineFragment.characterRange.location) }
      return true
    }
    return starts
  }

  extension OnScreen {
    /// The grip (Task 9 of 1f.1): a quiet control at the trailing edge of the line that holds the caret, placed as the
    /// web's `editor-touch-handle` over the row, taking no room from the words (Correction 2). A press on it is the one
    /// way the caret's line lifts; its touch is `LinesUITests`'.
    @MainActor
    @Suite struct LineGripTests {
      private func bullets(_ words: [String], width: CGFloat = 390, safeArea: CGFloat = 0,
        category: UIContentSizeCategory = .large
      ) throws -> Screen {
        try Screen.editing(
          words.enumerated().map { block(["a", "b", "c", "d"][$0.offset], "bulletListItem", text: $0.element) },
          width: width, height: 844, safeArea: safeArea, category: category)
      }

      private func lineCell(_ item: Int, in screen: Screen) throws -> LineBlockCell {
        try #require(try screen.cell(item) as? LineBlockCell, "row \(item) has no line")
      }

      /// The cell laid out as the list lays it out now.
      private func laidOut(_ item: Int, in screen: Screen) throws -> LineBlockCell {
        _ = screen.list
        let rowCell = try lineCell(item, in: screen)
        rowCell.layoutIfNeeded()
        return rowCell
      }

      /// The middle of the line's first line, in the cell.
      private func firstLineMiddle(of rowCell: LineBlockCell) -> CGFloat {
        rowCell.line.frame.minY + rowCell.firstLineMidline(traits: rowCell.traitCollection)
      }

      // MARK: when it shows

      @Test func only_the_caret_s_line_shows_the_grip() throws {
        let screen = try bullets(["a", "b", "c"])
        try screen.focus(1)
        for item in 0..<3 {
          #expect(try laidOut(item, in: screen).grip.isHidden == (item != 1), "row \(item)")
        }
        screen.window.endEditing(true)
        for item in 0..<3 {
          #expect(try laidOut(item, in: screen).grip.isHidden, "row \(item) after the caret left")
        }
      }

      @Test func on_the_mac_no_grip_shows() throws {
        let screen = try bullets(["a", "b", "c"])
        screen.controller.dragsLines = false
        try screen.focus(1)
        #expect(try laidOut(1, in: screen).grip.isHidden)
      }

      // MARK: what it is

      @Test func the_grip_is_the_web_s_handle() throws {
        let screen = try bullets(["a", "b", "c"])
        try screen.focus(1)
        let handle = try laidOut(1, in: screen).grip
        #expect(handle.frame.size == LineGrip.size)
        let symbol = String(describing: handle.glyph.image)
        #expect(symbol.contains("line.3.horizontal"), "the symbol drawn: \(symbol)")
        #expect(handle.glyph.tintColor == .secondaryLabel)
        #expect(handle.backgroundColor == nil || handle.backgroundColor == .clear, "no backing")
        #expect(handle.isAccessibilityElement)
        #expect(handle.accessibilityLabel == "Drag current section or block")
        #expect(handle.accessibilityTraits.contains(.button))
        #expect(handle.allTargets.isEmpty, "a tap does nothing")
      }

      /// VoiceOver reaches the grip after the words while it shows, on a to-do's row too, a keystroke after.
      @Test func voice_over_reaches_the_grip_after_the_words() throws {
        let screen = try Screen.editing(
          [block("a", "bulletListItem", text: "a"), referenceRow("r", "k-r", "Read the lease")],
          tasks: [openTodo("k-r")], today: gripDay)
        func read(_ rowCell: UICollectionViewCell) -> [AnyObject] {
          (rowCell.accessibilityElements ?? []).map { $0 as AnyObject }
        }
        let textRow = try laidOut(0, in: screen)
        #expect(!read(textRow).contains { $0 === textRow.grip }, "hidden: not read")
        try screen.focus(0)
        #expect(read(textRow).last === textRow.grip)

        let todoRow = try #require(try laidOut(1, in: screen) as? TodoBlockCell)
        let words = try screen.focus(1)
        _ = try laidOut(1, in: screen)
        let storedBefore = todoRow.accessibilityListsStored
        words.insertText("s")
        _ = try laidOut(1, in: screen)
        #expect(todoRow.accessibilityListsStored == storedBefore, "a keystroke stores the row's elements no more")
        #expect(read(todoRow).last === todoRow.grip, "after a keystroke: \(read(todoRow))")
        #expect(read(todoRow).contains { $0 === todoRow.planButton })
        #expect(!read(textRow).contains { $0 === textRow.grip }, "the caret left a")
        screen.window.endEditing(true)
        _ = try laidOut(1, in: screen)
        #expect(!read(todoRow).contains { $0 === todoRow.grip }, "the caret left the to-do")
        #expect(read(todoRow).contains { $0 === todoRow.planButton })
      }

      // MARK: where it is

      @Test(arguments: [CGFloat(0), 44])
      func the_grip_sits_at_the_row_s_trailing_edge(safeArea: CGFloat) throws {
        let screen = try bullets(["a", "b", "c"], width: 844, safeArea: safeArea)
        try screen.focus(1)
        let rowCell = try laidOut(1, in: screen)
        #expect(rowCell.safeAreaInsets.right == safeArea, "the safe area reached the row")
        let edge = rowCell.bounds.maxX - rowCell.safeAreaInsets.right
        #expect(near(rowCell.grip.frame.maxX, edge), "its maxX: \(rowCell.grip.frame)")
        #expect(near(rowCell.grip.frame.midY, firstLineMiddle(of: rowCell)), "its midY: \(rowCell.grip.frame)")
        let gripIndex = try #require(rowCell.subviews.firstIndex(of: rowCell.grip))
        let wordsIndex = try #require(rowCell.subviews.firstIndex(of: rowCell.line))
        #expect(gripIndex > wordsIndex, "over the words")
      }

      @Test func in_a_right_to_left_layout_the_grip_is_on_the_left() throws {
        // A view's direction follows its semantic content attribute: made right to left through the appearance proxy.
        UIView.appearance().semanticContentAttribute = .forceRightToLeft
        defer { UIView.appearance().semanticContentAttribute = .unspecified }
        let screen = try bullets(["a", "b", "c"])
        defer { screen.window.isHidden = true }
        try screen.focus(1)
        let rowCell = try laidOut(1, in: screen)
        #expect(rowCell.effectiveUserInterfaceLayoutDirection == .rightToLeft)
        let edge = rowCell.bounds.minX + rowCell.safeAreaInsets.left
        #expect(near(rowCell.grip.frame.minX, edge), "its minX: \(rowCell.grip.frame)")
        #expect(near(rowCell.grip.frame.midY, firstLineMiddle(of: rowCell)), "its midY: \(rowCell.grip.frame)")
        let seenGrip = rowCell.grip.convert(rowCell.grip.bounds, to: nil)
        let seenWords = rowCell.line.convert(rowCell.line.bounds, to: nil)
        #expect(seenGrip.maxX < seenWords.midX, "left of the words: \(seenGrip) against \(seenWords)")
      }

      @Test func with_the_plan_button_the_grip_stands_leading_of_it() throws {
        let screen = try Screen.editing(
          [referenceRow("r", "k-r", "Read the lease"), block("a", "paragraph", text: "a")],
          tasks: [openTodo("k-r")], today: gripDay)
        let rowCell = try #require(try laidOut(0, in: screen) as? TodoBlockCell)
        #expect(!rowCell.planButton.isHidden, "the row shows Plan for today")
        let wordsBefore = rowCell.line.frame
        try screen.focus(0)
        _ = try laidOut(0, in: screen)
        #expect(!rowCell.grip.isHidden)
        #expect(near(rowCell.grip.frame.maxX, rowCell.planButton.frame.minX), "its maxX: \(rowCell.grip.frame)")
        #expect(near(rowCell.grip.frame.midY, firstLineMiddle(of: rowCell)), "its midY: \(rowCell.grip.frame)")
        #expect(rowCell.line.frame == wordsBefore, "the words keep their frame")
      }

      @Test func at_the_largest_size_the_grip_is_at_the_trailing_edge() throws {
        let screen = try Screen.editing(
          [referenceRow("r", "k-r", "Read the lease"), block("a", "paragraph", text: "a")],
          tasks: [openTodo("k-r")], height: 3000, category: .accessibilityExtraExtraExtraLarge, today: gripDay)
        let rowCell = try #require(try laidOut(0, in: screen) as? TodoBlockCell)
        #expect(!rowCell.planButton.isHidden, "the row shows Plan for today")
        #expect(rowCell.planButton.frame.minY >= rowCell.line.frame.maxY - 0.5, "the plan button under the words")
        let heightBefore = rowCell.frame.height
        try screen.focus(0)
        _ = try laidOut(0, in: screen)
        #expect(!rowCell.grip.isHidden)
        let edge = rowCell.bounds.maxX - rowCell.safeAreaInsets.right
        #expect(near(rowCell.grip.frame.maxX, edge), "its maxX: \(rowCell.grip.frame)")
        #expect(near(rowCell.grip.frame.midY, firstLineMiddle(of: rowCell)), "its midY: \(rowCell.grip.frame)")
        #expect(rowCell.frame.height == heightBefore, "the row's height unchanged by the caret")
      }

      // MARK: it takes no room

      /// Words that fill a bullet's line to its last few points at this size, read from a line of the same kind.
      private func fullLine(category: UIContentSizeCategory) throws -> (words: String, room: CGFloat) {
        let probe = try bullets(["x"], category: category)
        defer { probe.window.isHidden = true }
        let words = try probe.line(0)
        let room = words.textContainer.size.width - 2 * words.textContainer.lineFragmentPadding
        let font = try #require(words.typingAttributes[.font] as? UIFont)
        func width(_ text: String) -> CGFloat { (text as NSString).size(withAttributes: [.font: font]).width }
        var text = "Fern"
        for letter in [" e", "e", "i"] {
          while width(text + letter) <= room - 1 { text += letter }
        }
        return (text, room)
      }

      @Test(arguments: [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
      func the_caret_s_row_keeps_its_height_and_its_wrap_when_the_grip_shows(category: UIContentSizeCategory) throws {
        let full = try fullLine(category: category)
        let wrapping = "Water the fern by the window, then the basil and the mint on the sill"
        let screen = try Screen.editing(
          [
            block("a", "bulletListItem", text: "a"), block("full", "bulletListItem", text: full.words),
            block("wraps", "bulletListItem", text: wrapping),
          ], height: 3000, category: category)
        for (item, name) in [(1, "the full line"), (2, "the wrapped line")] {
          let rowCell = try laidOut(item, in: screen)
          let height = rowCell.frame.height
          let wordsFrame = rowCell.line.frame
          let starts = try lineStarts(of: rowCell.line)
          var wordsEnd: CGFloat?
          if item == 1 {
            #expect(starts.count == 1, "\(name) is one line")
            let used = try #require(rowCell.line.textLayoutManager?.usageBoundsForTextContainer.width)
            #expect(full.room - used < 16, "\(name) fills its row: \(used) of \(full.room)")
            let words = rowCell.line
            wordsEnd = words.frame.minX + words.textContainerInset.left + words.textContainer.lineFragmentPadding + used
          } else {
            #expect(starts.count >= 2, "\(name) wraps")
          }
          #expect(rowCell.grip.isHidden)

          try screen.focus(item)
          for pass in ["once", "once more"] {
            if pass == "once more" { rowCell.setNeedsLayout() }
            _ = try laidOut(item, in: screen)
            #expect(!rowCell.grip.isHidden, "\(name): the grip shows")
            #expect(rowCell.frame.height == height, "\(name), laid out \(pass): its height")
            #expect(rowCell.line.frame == wordsFrame, "\(name), laid out \(pass): its words' frame")
            #expect(try lineStarts(of: rowCell.line) == starts, "\(name), laid out \(pass): its wrap")
          }
          if let wordsEnd {
            #expect(rowCell.grip.frame.minX < wordsEnd, "\(name): the grip lies over the words' last points")
          }
        }
      }

      // MARK: a press on it

      @Test func a_press_on_the_grip_holds_the_caret_s_line() throws {
        let screen = try bullets(["a", "b", "c"])
        try screen.focus(1)
        let rowCell = try laidOut(1, in: screen)
        let handle = rowCell.grip
        let middle = CGPoint(x: handle.bounds.midX, y: handle.bounds.midY)
        #expect(rowCell.hitTest(handle.convert(middle, to: rowCell), with: nil) === handle, "the touch is the grip's")
        let centre = handle.convert(middle, to: screen.list)
        #expect(screen.controller.heldForLift(at: IndexPath(item: 1, section: 0), point: centre) == ["b"])

        // The lift ends editing: the grip goes with the caret, before the drag begins.
        let prepared = screen.controller.prepareLift(at: IndexPath(item: 1, section: 0))
        #expect(prepared?.lifted == .line("b"))
        #expect(prepared?.held == ["b"])
        #expect(!rowCell.gripShown)
        #expect(rowCell.grip.isHidden)
        #expect(!rowCell.line.isFirstResponder)
      }

      // MARK: what a keystroke does

      /// A keystroke that changes neither the row's size, the words' frame, the safe area, the text size nor the
      /// direction places the grip no more (a text row, one holding a chip, whose midline is read from its layout, and
      /// a to-do row beside `Plan for today`); a change of the safe area places it again.
      @Test(arguments: ["text", "chip", "todo"])
      func a_keystroke_on_the_caret_s_row_places_the_grip_no_more(kind: String) throws {
        let firstRow: Block =
          switch kind {
          case "chip": Block(id: "r", type: "paragraph", content: .array([run("Meet "), gripChip, run(" ok")]))
          case "todo": referenceRow("r", "k-r", "Read the lease")
          default: block("r", "bulletListItem", text: "Long walk")
          }
        let screen = try Screen.editing(
          [firstRow, block("a", "paragraph", text: "a")], tasks: [openTodo("k-r")], today: gripDay)
        let words = try screen.focus(0)
        let rowCell = try laidOut(0, in: screen)
        let placed = rowCell.gripPlacements
        #expect(placed >= 1, "placed when the caret came in")

        for letter in ["s", "o", "k"] {
          words.insertText(letter)
          _ = try laidOut(0, in: screen)
        }
        #expect(
          rowCell.gripPlacements == placed,
          "\(kind): three keystrokes placed the grip \(rowCell.gripPlacements - placed) times")
        #expect(!rowCell.grip.isHidden)
        #expect(near(rowCell.grip.frame.midY, firstLineMiddle(of: rowCell)), "still on the first line")

        screen.controller.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 44, bottom: 0, right: 44)
        screen.controller.view.layoutIfNeeded()
        _ = try laidOut(0, in: screen)
        #expect(rowCell.gripPlacements > placed, "a new safe area places it again")
        if kind != "todo" {
          let edge = rowCell.bounds.maxX - rowCell.safeAreaInsets.right
          #expect(near(rowCell.grip.frame.maxX, edge), "at the new edge: \(rowCell.grip.frame)")
        }
      }
    }
  }
#endif
