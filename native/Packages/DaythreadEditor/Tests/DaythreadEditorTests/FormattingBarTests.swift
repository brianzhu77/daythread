#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// The phone's bar (§19.7, D86, D88, Correction 3, Rulings 2, 10, 11, 16): the focused line's input accessory, its
    /// items acting on that line through the page, each item's state read from the row and the line's own undo.
    @MainActor
    @Suite struct FormattingBarTests {
      /// The rows as listed: a heading, two bullets, a bullet nested under the second, a to-do.
      private enum Row: Int { case h, a, b, c, t }

      /// A heading `h`, bullets `a` and `b`, a bullet `c` nested under `b`, a to-do `t`.
      private func page() -> [Block] {
        [
          block("h", "heading", ["level": .number("1")], text: "h"), block("a", "bulletListItem", text: "a"),
          block("b", "bulletListItem", text: "b", children: [block("c", "bulletListItem", text: "c")]),
          Block(
            id: "t", type: "task",
            props: [
              "taskId": .string("editor-task:t"), "role": .string("plan"), "planDate": .string("2026-10-22"),
            ],
            content: .array([run("t")])),
        ]
      }

      /// The page on screen with the phone's placement.
      private func barScreen(_ placement: BarPlacement = .accessory) throws -> Screen {
        let screen = try Screen.editing(page())
        screen.controller.barPlacement = placement
        return screen
      }

      private func shownBar(_ screen: Screen) -> FormattingBar { screen.controller.formattingBar }

      /// A bar item as a tap runs it.
      private func tap(_ item: UIBarButtonItem) throws {
        try #require(item.primaryAction, "the item has no action").performWithSender(nil, target: nil)
      }

      private func focused(_ screen: Screen) throws -> LineTextView {
        try #require(screen.controller.focusedLine, "no line has the keyboard")
      }

      /// The top-level blocks' ids, each followed by its children's ids in brackets when it has any.
      private func outline(_ screen: Screen) throws -> [String] {
        try screen.blocks().map { found in
          found.children.isEmpty ? found.id : "\(found.id)[\(found.children.map(\.id).joined(separator: ","))]"
        }
      }

      @Test func the_focused_line_shows_the_bar() throws {
        let screen = try barScreen()
        let typedIn = try screen.focus(Row.b.rawValue)

        // The accessory is a plain container holding the toolbar inside its margins, so the toolbar's glass groups,
        // drawn wider than the toolbar, stay on the screen.
        #expect(typedIn.inputAccessoryView === shownBar(screen).accessory)
        #expect(shownBar(screen).toolbar.superview === shownBar(screen).accessory)
        #expect(!(shownBar(screen).accessory is UIToolbar))
        let labels = shownBar(screen).toolbar.items?.compactMap(\.accessibilityLabel)
        #expect(labels == ["Line style", "Insert block", "Outdent", "Indent", "Undo", "Redo", "Hide keyboard"])
        #expect(screen.controller.barState != nil)
      }

      @Test func the_nesting_items_follow_the_row() throws {
        let screen = try barScreen()
        let shown = shownBar(screen)

        try screen.focus(Row.a.rawValue)
        #expect(!shown.indentItem.isEnabled, "indent on in a")
        #expect(!shown.outdentItem.isEnabled, "outdent on in a")
        #expect(screen.controller.barState?.canIndent == false)

        try screen.focus(Row.b.rawValue)
        #expect(shown.indentItem.isEnabled, "indent off in b")
        #expect(screen.controller.barState?.canIndent == true)

        try screen.focus(Row.c.rawValue)
        #expect(shown.outdentItem.isEnabled, "outdent off in c")
        #expect(screen.controller.barState?.canOutdent == true)

        try screen.focus(Row.h.rawValue)
        #expect(!shown.indentItem.isEnabled, "indent on in h")
        #expect(!shown.outdentItem.isEnabled, "outdent on in h")
      }

      @Test func indent_and_outdent_act_on_the_line() throws {
        let screen = try barScreen()
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        try screen.focus(Row.b.rawValue, at: 1)

        try tap(shownBar(screen).indentItem)

        #expect(try outline(screen) == ["h", "a[b]", "t"])
        #expect(reports == 1)
        #expect(try focused(screen).rowID == "b")
        #expect(try focused(screen).selectedRange == NSRange(location: 1, length: 0), "the caret kept")
        #expect(shownBar(screen).outdentItem.isEnabled, "outdent off once b is nested")

        try tap(shownBar(screen).outdentItem)

        #expect(try outline(screen) == ["h", "a", "b[c]", "t"])
        #expect(reports == 2)
        #expect(try focused(screen).rowID == "b")
        #expect(try focused(screen).selectedRange == NSRange(location: 1, length: 0), "the caret kept")
      }

      @Test func undo_and_redo_follow_the_line_s_manager() throws {
        let screen = try barScreen()
        let shown = shownBar(screen)
        let typedIn = try screen.focus(Row.b.rawValue)
        #expect(!shown.undoItem.isEnabled, "undo on with nothing typed")
        #expect(!shown.redoItem.isEnabled, "redo on with nothing undone")

        typedIn.insertText("x")
        #expect(screen.wait { shown.undoItem.isEnabled }, "undo off after x typed")
        #expect(screen.controller.barState?.canUndo == true)

        try tap(shown.undoItem)
        #expect(screen.wait { (try? focused(screen).text) == "b" }, "the words not back")
        #expect(try screen.blocks().first { $0.id == "b" }.map { InlineContent($0.content).plain } == "b")
        #expect(screen.wait { shown.redoItem.isEnabled }, "redo off after the undo")

        try tap(shown.redoItem)
        #expect(screen.wait { (try? focused(screen).text) == "bx" }, "the redo did nothing")
        #expect(try screen.blocks().first { $0.id == "b" }.map { InlineContent($0.content).plain } == "bx")
      }

      @Test func undo_is_off_after_a_change_of_kind() throws {
        let screen = try barScreen()
        let shown = shownBar(screen)
        let typedIn = try screen.focus(Row.a.rawValue)
        typedIn.insertText("x")
        #expect(screen.wait { shown.undoItem.isEnabled }, "undo off after x typed")

        try screen.press(typedIn, "7", [.shift, .command])

        #expect(try screen.blocks().first { $0.id == "a" }?.type == "numberedListItem")
        #expect(!shown.undoItem.isEnabled, "undo still on after the kind changed")
        #expect(screen.controller.barState?.canUndo == false)
      }

      @Test func hide_keyboard_ends_editing() throws {
        let screen = try barScreen()
        try screen.focus(Row.b.rawValue)
        #expect(screen.controller.barState != nil)

        try tap(shownBar(screen).hideKeyboardItem)

        #expect(screen.controller.focusedLine == nil)
        #expect(screen.controller.barState == nil)
      }

      /// Correction 3: the row facts are read when the caret enters another row and after a redraw, never on a
      /// keystroke that stays in its row; each keystroke refreshes the bar once.
      @Test func a_keystroke_reads_no_row_facts_and_a_new_row_reads_them_once() throws {
        let screen = try barScreen()
        let controller = screen.controller
        let typedIn = try screen.focus(Row.b.rawValue)
        let undoing = try #require(typedIn.undoManager)
        // Undo on first, so the keystrokes below change nothing of the undo state but their own refresh.
        typedIn.insertText("x")
        #expect(screen.wait { undoing.canUndo && undoing.groupingLevel == 0 && controller.barState?.canUndo == true })
        let reads = controller.barRowReads
        let refreshes = controller.barRefreshes

        for _ in 0..<3 { typedIn.insertText("y") }
        #expect(screen.wait { undoing.groupingLevel == 0 })
        #expect(controller.barRowReads == reads, "a keystroke read the row facts")
        #expect(controller.barRefreshes == refreshes + 3)

        typedIn.selectedRange = NSRange(location: 1, length: 0)
        #expect(controller.barRowReads == reads, "a caret move inside the row read the row facts")

        try screen.focus(Row.c.rawValue)
        #expect(controller.barRowReads == reads + 1)

        let back = try screen.focus(Row.b.rawValue)
        #expect(controller.barRowReads == reads + 2)

        try screen.press(back, "\t")
        #expect(try outline(screen) == ["h", "a[b]", "t"])
        #expect(controller.barRowReads == reads + 3)
        #expect(controller.barState?.canOutdent == true)
      }

      /// Ruling P25: a restructure reads the row facts once, after the caret is placed on its row. A Return at the end
      /// of `c` (nested under `b`) makes a new bullet after it, where Indent is on (it was off in `c`, the first of its
      /// list): the bar shows the new row's facts, read from the page as it is now with the placed caret.
      @Test func a_return_reads_the_row_facts_once_and_shows_the_new_row_s() throws {
        let screen = try barScreen()
        let controller = screen.controller
        let typedIn = try screen.focus(Row.c.rawValue)
        #expect(screen.wait { controller.barState != nil })
        #expect(controller.barState?.canIndent == false, "c is the first of its list")
        let reads = controller.barRowReads

        typedIn.insertText("\n")
        _ = screen.list

        #expect(controller.barRowReads == reads + 1, "a Return read the row facts more than once")
        let line = try focused(screen)
        let id = try #require(line.rowID)
        #expect(id != "c", "the caret is on the new row")
        let page = EditablePage(document: try #require(controller.document), pageDate: nil)
        let caret = EditablePage.Caret(block: id, offset: line.selectedRange.location)
        let state = try #require(controller.barState)
        #expect(state.style == page.lineStyle(of: id))
        #expect(state.canOutdent == page.canPress(.shiftTab, at: caret))
        #expect(state.canIndent == page.canPress(.tab, at: caret))
        #expect(state.canIndent, "the new bullet after c can be indented under it")
      }

      /// Ruling P25, pinned: a Tab reads the row facts once.
      @Test func a_tab_reads_the_row_facts_once() throws {
        let screen = try barScreen()
        let controller = screen.controller
        let typedIn = try screen.focus(Row.b.rawValue)
        #expect(screen.wait { controller.barState != nil })
        let reads = controller.barRowReads

        try screen.press(typedIn, "\t")

        #expect(try outline(screen) == ["h", "a[b]", "t"])
        #expect(controller.barRowReads == reads + 1)
      }

      /// Ruling P25: a Backspace that joins two lines reads the row facts once, for the line joined into.
      @Test func a_backspace_joining_two_lines_reads_the_row_facts_once() throws {
        let screen = try Screen.editing([
          block("a", "bulletListItem", text: "one"), block("b", "paragraph", text: "two"),
          block("c", "paragraph", text: "three"),
        ])
        let controller = screen.controller
        controller.barPlacement = .accessory
        let typedIn = try screen.focus(1, at: 0)
        #expect(screen.wait { controller.barState != nil })
        let reads = controller.barRowReads

        typedIn.deleteBackward()
        _ = screen.list

        #expect(try screen.words() == ["onetwo", "three"])
        #expect(try focused(screen).rowID == "a")
        #expect(controller.barRowReads == reads + 1, "a join read the row facts more than once")
        #expect(controller.barState?.style == .bullet)
      }

      @Test func an_item_commits_his_composition_first() throws {
        let screen = try barScreen()
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }
        let typedIn = try screen.focus(Row.b.rawValue)
        typedIn.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))
        #expect(typedIn.markedTextRange != nil)

        try tap(shownBar(screen).indentItem)

        #expect(reports.count == 2)
        let committed = Document.blocks(try #require(reports.first)).first { $0.id == "b" }
        #expect(committed.map { InlineContent($0.content).plain } == "bni", "the commit first, b still top level")
        #expect(try outline(screen) == ["h", "a[b]", "t"])
        let nested = try screen.blocks().first { $0.id == "a" }?.children.first
        #expect(nested.map { InlineContent($0.content).plain } == "bni")
      }

      /// Ruling 16: while the keyboard holder holds the keyboard no line has it, and the items do nothing.
      @Test func the_items_do_nothing_while_the_holder_has_the_keyboard() throws {
        let screen = try barScreen()
        let shown = shownBar(screen)
        let typedIn = try screen.focus(Row.b.rawValue)
        typedIn.insertText("x")
        #expect(screen.wait { shown.undoItem.isEnabled }, "undo off after x typed")
        let before = try #require(screen.controller.document)
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }

        screen.controller.holdKeyboard(from: typedIn)
        defer { screen.controller.releaseKeyboardHold() }
        #expect(screen.controller.focusedLine == nil)
        #expect(screen.holdsKeyboard)

        for item in [shown.outdentItem, shown.indentItem, shown.undoItem, shown.redoItem, shown.hideKeyboardItem] {
          try tap(item)
        }

        #expect(screen.controller.document?.utf8.elementsEqual(before.utf8) == true)
        #expect(reports == 0)
        #expect(screen.holdsKeyboard, "the hold let the keyboard go")
      }

      @Test func there_is_no_bar_on_the_mac_placement() throws {
        let screen = try barScreen(.none)
        let typedIn = try screen.focus(Row.b.rawValue)

        #expect(typedIn.inputAccessoryView == nil)
      }

      /// The page as `page()` draws it, `b` nested under `a` (another device pressed Tab in `b`).
      private func pageWithBUnderA(_ words: String = "b") -> String {
        Document.write([
          block("h", "heading", ["level": .number("1")], text: "h"),
          block(
            "a", "bulletListItem", text: "a",
            children: [block("b", "bulletListItem", text: words, children: [block("c", "bulletListItem", text: "c")])]),
          Block(
            id: "t", type: "task",
            props: ["taskId": .string("editor-task:t"), "role": .string("plan"), "planDate": .string("2026-10-22")],
            content: .array([run("t")])),
        ])
      }

      /// Correction 3: the row facts are read again after every redraw, a change from outside's too, with no keystroke.
      @Test func a_change_from_outside_reads_the_row_facts_again() throws {
        let screen = try barScreen()
        let shown = shownBar(screen)
        let typedIn = try screen.focus(Row.b.rawValue)
        #expect(shown.indentItem.isEnabled && !shown.outdentItem.isEnabled, "b at the top level")
        let selection = typedIn.selectedRange

        screen.controller.replace(document: pageWithBUnderA(), in: try makeWorkspace())
        _ = screen.list

        #expect(try outline(screen) == ["h", "a[b]", "t"])
        #expect(typedIn.isFirstResponder && typedIn.text == "b" && typedIn.selectedRange == selection)
        #expect(screen.controller.barState?.canOutdent == true)
        #expect(shown.outdentItem.isEnabled, "Outdent off with b nested")
        #expect(screen.controller.barState?.canIndent == false)
        #expect(!shown.indentItem.isEnabled, "Indent on with b first under a")
      }

      /// Words from outside in the focused line: the bar's Undo says what the line's own undo can do.
      @Test func words_from_outside_in_the_focused_line_leave_undo_as_the_line_has_it() throws {
        let screen = try barScreen()
        let shown = shownBar(screen)
        let typedIn = try screen.focus(Row.b.rawValue)
        let undoing = try #require(typedIn.undoManager)
        typedIn.insertText("x")
        #expect(screen.wait { undoing.canUndo && undoing.groupingLevel == 0 && shown.undoItem.isEnabled })

        screen.controller.replace(document: pageWithBUnderA("b from elsewhere"), in: try makeWorkspace())
        _ = screen.list

        #expect(typedIn.isFirstResponder && typedIn.text == "b from elsewhere")
        let canUndo = undoing.canUndo
        #expect(!canUndo, "the line's undo kept his x under the words from outside")
        #expect(shown.undoItem.isEnabled == canUndo, "the bar's Undo \(shown.undoItem.isEnabled), the line's \(canUndo)")
        #expect(screen.controller.barState?.canUndo == canUndo)
        #expect(shown.outdentItem.isEnabled, "Outdent off with b nested")
      }
    }
  }
#endif
