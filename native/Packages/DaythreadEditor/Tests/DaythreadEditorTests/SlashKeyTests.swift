#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// `p` a paragraph (empty unless `words`), `w` `Call`, `g` a bullet `Garden` with `n` `Basil` nested under it.
  private func keyPage(p words: String? = nil) -> [Block] {
    [
      block("p", "paragraph", text: words), block("w", "paragraph", text: "Call"),
      block("g", "bulletListItem", text: "Garden", children: [block("n", "paragraph", text: "Basil")]),
    ]
  }

  /// The rows a line takes in the list, in order.
  private enum Row: Int {
    case p, w, g, n
  }

  private let up = UIKeyCommand.inputUpArrow
  private let down = UIKeyCommand.inputDownArrow
  private let escape = UIKeyCommand.inputEscape

  extension OnScreen {
    /// The open `/` list's keys (§19.5, Rulings 3, 5, 6 and 10, Review Focus 1): Return picks the highlighted row, ↑
    /// and ↓ move the highlight, Escape closes it; with text marked every key is the input method's, and with no list
    /// shown every key is the line's.
    @MainActor
    @Suite struct SlashKeyTests {
      private func type(_ characters: String, in line: LineTextView) {
        for character in characters { line.insertText(String(character)) }
      }

      /// Every line of the page, nested ones included.
      private func lineCount(_ screen: Screen) throws -> Int {
        func count(_ blocks: [Block]) -> Int { blocks.reduce(0) { $0 + 1 + count($1.children) } }
        return count(try screen.blocks())
      }

      private func highlighted(_ screen: Screen) -> Int? {
        screen.controller.caretList?.highlighted
      }

      /// The list is open and its rows shown.
      private func isShown(_ screen: Screen) -> Bool {
        screen.controller.slash != nil && screen.controller.caretList.map { !$0.isHidden } == true
      }

      /// Whether the line has an Escape command and takes it.
      private func takesEscape(_ line: LineTextView) -> Bool {
        guard let command = line.keyCommands?.first(where: { $0.input == escape && $0.modifierFlags == [] }),
          let action = command.action
        else { return false }
        return line.canPerformAction(action, withSender: command)
      }

      private func hasEscape(_ line: LineTextView) -> Bool {
        line.keyCommands?.contains { $0.input == escape } == true
      }

      @Test func return_picks_the_highlighted_row_by_both_ways_in() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        type("/h2", in: typedIn)
        #expect(screen.controller.caretList?.rows.map(\.title) == ["Heading 2"])
        let lines = try lineCount(screen)

        typedIn.insertText("\n")

        let first = try screen.blocks()[0]
        #expect(first.id == "p")
        #expect(first.type == "heading")
        #expect(first.props["level"]?.intValue == 2)
        #expect(InlineContent(first.content).plain == "")
        #expect(try lineCount(screen) == lines, "Return split the line")
        #expect(screen.controller.slash == nil)

        // A new empty paragraph after `Call`, then `/h3` and the keyboard's Return through the delegate.
        let call = try screen.focus(Row.w.rawValue)
        call.insertText("\n")
        _ = screen.list
        #expect(screen.wait { screen.controller.focusedLine?.rowID != "w" })
        let fresh = try #require(screen.controller.focusedLine)
        let made = try #require(fresh.rowID)
        type("/h3", in: fresh)
        #expect(screen.controller.caretList?.rows.map(\.title) == ["Heading 3"])
        let before = try lineCount(screen)

        #expect(
          fresh.delegate?.textView?(fresh, shouldChangeTextIn: NSRange(location: 3, length: 0), replacementText: "\n")
            == false)

        let picked = try #require(try screen.blocks().first { $0.id == made })
        #expect(picked.type == "heading")
        #expect(picked.props["level"]?.intValue == 3)
        #expect(InlineContent(picked.content).plain == "")
        #expect(try lineCount(screen) == before, "Return split the line")
        #expect(screen.controller.slash == nil)
      }

      @Test func the_arrows_move_the_highlight_and_wrap() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("/")
        #expect(highlighted(screen) == 0)
        let lineDelegate = try #require(typedIn.delegate as? LineTextViewDelegate)
        #expect(lineDelegate.lineTextViewListIsOpen(typedIn))

        #expect(try screen.takesKey(typedIn, down))
        try screen.press(typedIn, down)
        try screen.press(typedIn, down)
        #expect(highlighted(screen) == 2)
        #expect(screen.controller.caretList?.rows[2].title == "Heading 2")
        // Up is the list's too on the page's first line, where it is the system's without a list.
        #expect(try screen.takesKey(typedIn, up))
        for _ in 0..<3 { try screen.press(typedIn, up) }
        #expect(highlighted(screen) == 8)
        #expect(screen.controller.caretList?.rows[8].title == "Separator")
        #expect(typedIn.isFirstResponder, "the arrows took the caret out of the line")
        #expect(typedIn.text == "/")

        typedIn.insertText("\n")

        #expect(try screen.blocks()[0].type == "divider")
        #expect(screen.controller.slash == nil)
      }

      @Test func the_arrows_skip_refused_rows() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.n.rawValue)
        type("/h", in: typedIn)
        let rows = try #require(screen.controller.caretList?.rows)
        #expect(rows.count == 5)
        #expect(rows.prefix(3).allSatisfy { !$0.pickable }, "the headings are refused in a nested line")
        #expect(highlighted(screen) == 3)
        #expect(rows[3].title == "Body")

        try screen.press(typedIn, down)
        #expect(highlighted(screen) == 4)
        try screen.press(typedIn, down)
        #expect(highlighted(screen) == 3)
      }

      @Test func escape_closes_and_keeps_the_text() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        type("/h", in: typedIn)
        #expect(isShown(screen))
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }

        #expect(takesEscape(typedIn))
        try screen.press(typedIn, escape)

        #expect(screen.controller.slash == nil)
        #expect(screen.controller.caretList?.isHidden == true)
        #expect(typedIn.text == "/h")
        #expect(try screen.words()[0] == "/h")
        #expect(reports == 0, "Escape changed the page")
        #expect(typedIn.isFirstResponder)

        typedIn.insertText("\n")

        #expect(try screen.words().prefix(3) == ["/h", "", "Call"])
      }

      @Test func escape_is_a_key_only_while_the_list_is_open() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        #expect(!hasEscape(typedIn))

        typedIn.insertText("/")
        #expect(hasEscape(typedIn))
        #expect(takesEscape(typedIn))

        try screen.press(typedIn, escape)
        #expect(screen.controller.slash == nil)
        #expect(!hasEscape(typedIn))
      }

      @Test func while_marked_the_arrows_escape_and_return_are_the_input_method_s() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("/")
        #expect(isShown(screen))
        typedIn.setMarkedText("h", selectedRange: NSRange(location: 1, length: 0))
        #expect(typedIn.markedTextRange != nil)

        #expect(try !screen.takesKey(typedIn, down))
        #expect(try !screen.takesKey(typedIn, up))
        #expect(!takesEscape(typedIn))

        typedIn.insertText("\n")

        #expect(typedIn.markedTextRange == nil)
        #expect(typedIn.text == "/h")
        let first = try screen.blocks()[0]
        #expect(first.type == "paragraph", "Return picked while he composed")
        #expect(InlineContent(first.content).plain == "/h")
        #expect(try lineCount(screen) == 4)
        #expect(isShown(screen))
        #expect(screen.controller.caretList?.rows.map(\.title) == SlashList.items(query: "h").map(\.title))
      }

      /// While he composes the line offers no Escape command at all (Chinese input is his daily use): only with
      /// nothing marked is it there.
      @Test func while_marked_the_line_offers_no_escape_command() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("/")
        #expect(isShown(screen))
        #expect(hasEscape(typedIn), "nothing marked: the list's Escape")

        typedIn.setMarkedText("h", selectedRange: NSRange(location: 1, length: 0))
        #expect(typedIn.markedTextRange != nil)
        #expect(isShown(screen), "the list stays while he composes")
        #expect(!hasEscape(typedIn), "an Escape command offered while text is marked")

        typedIn.unmarkText()
        #expect(typedIn.markedTextRange == nil)
        #expect(isShown(screen))
        #expect(hasEscape(typedIn), "the composition ended: the list's Escape again")
      }

      /// Ruling 6: the highlight goes back to the first row at a change of the query only. A redraw from outside that
      /// leaves the query and its rows as they were keeps it where he moved it.
      @Test func a_redraw_keeps_the_highlight_and_a_new_query_resets_it() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        type("/he", in: typedIn)
        #expect(screen.controller.caretList?.rows.map(\.title) == ["Heading 2", "Heading 1", "Heading 3"])
        try screen.press(typedIn, down)
        try screen.press(typedIn, down)
        #expect(highlighted(screen) == 2)

        let changed = [
          block("p", "paragraph", text: "/he"), block("w", "paragraph", text: "Called"),
          block("g", "bulletListItem", text: "Garden", children: [block("n", "paragraph", text: "Basil")]),
        ]
        screen.controller.replace(document: Document.write(changed), in: try makeWorkspace())
        _ = screen.list
        #expect(try screen.line(Row.w.rawValue).text == "Called")
        #expect(screen.controller.redrawnRows.contains("w"))
        #expect(isShown(screen))
        #expect(highlighted(screen) == 2, "the redraw moved the highlight")
        #expect(screen.controller.caretList?.list.indexPathsForSelectedItems == [IndexPath(item: 2, section: 0)])

        // `/hea` lists the same three rows, but the query changed.
        typedIn.insertText("a")
        #expect(screen.controller.caretList?.rows.map(\.title) == ["Heading 2", "Heading 1", "Heading 3"])
        #expect(highlighted(screen) == 0, "a new query keeps the highlight")
      }

      @Test func backspacing_the_slash_closes_the_list_and_return_splits_again() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("/")
        #expect(isShown(screen))

        typedIn.deleteBackward()
        #expect(screen.controller.slash == nil)
        #expect(!hasEscape(typedIn))

        typedIn.insertText("\n")

        #expect(try screen.words() == ["", "", "Call", "Garden"])
      }

      @Test func with_no_rows_return_is_the_line_s() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.w.rawValue)
        type("/xyz", in: typedIn)
        #expect(typedIn.text == "Call/xyz")
        #expect(screen.controller.slash != nil, "closed, not hidden")
        #expect(screen.controller.caretList?.isHidden == true)
        let lineDelegate = try #require(typedIn.delegate as? LineTextViewDelegate)
        #expect(!lineDelegate.lineTextViewListIsOpen(typedIn), "a hidden list is open for the keys")
        #expect(!hasEscape(typedIn))

        typedIn.insertText("\n")

        #expect(try screen.words() == ["", "Call/xyz", "", "Garden"])
        #expect(screen.controller.slash == nil)
      }

      @Test func with_every_row_refused_return_does_nothing() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.n.rawValue)
        type("/head", in: typedIn)
        #expect(screen.controller.caretList?.rows.allSatisfy { !$0.pickable } == true)
        #expect(highlighted(screen) == nil)
        let before = screen.controller.document
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }

        typedIn.insertText("\n")

        #expect(screen.controller.document == before)
        #expect(reports == 0)
        #expect(isShown(screen))
        #expect(typedIn.text == "Basil/head")
        #expect(typedIn.isFirstResponder)
      }

      @Test func the_arrows_leave_the_row_as_before_with_no_list() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.w.rawValue, at: 2)
        #expect(!hasEscape(typedIn))
        #expect(try screen.takesKey(typedIn, up))
        #expect(try screen.takesKey(typedIn, down))
        try screen.press(typedIn, up)
        _ = screen.list
        #expect(try screen.line(Row.p.rawValue).isFirstResponder, "Up did not go to the row above")
      }

      // MARK: the `/` line scrolled out of view (Correction 14, R26)

      /// `p` `/`'s line at the top, then 40 lines of their own: long enough to scroll `p` out of view.
      private func longPage() -> [Block] {
        [block("p", "paragraph", text: nil)] + (0..<40).map { block("l\($0)", "paragraph", text: "Line \($0)") }
      }

      /// The page scrolled to its end, the `/`'s line (item 0) out of view and still holding the keyboard and the list.
      ///
      /// Measured (the fix wave, F1's premise): UIKit keeps the cell of the line that holds the keyboard after it
      /// scrolls out of view, neither hidden nor out of `indexPathsForVisibleItems` (1549 points past it, three
      /// seconds of turns after), so `shownCell(at:)` still answers with it. The test asserts the scroll by frame.
      private func scrollTheSlashLineAway(_ screen: Screen, _ typedIn: LineTextView) throws {
        let page = screen.list
        page.setContentOffset(
          CGPoint(x: 0, y: page.contentSize.height + page.adjustedContentInset.bottom - page.bounds.height),
          animated: false)
        _ = screen.list
        let slashRow = try #require(page.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))).frame
        let visible = page.bounds.inset(by: page.adjustedContentInset)
        try #require(!slashRow.intersects(visible), "the `/`'s line \(slashRow) is still in view \(visible)")
        try #require(typedIn.isFirstResponder, "the scroll took the keyboard from the `/`'s line")
        try #require(isShown(screen), "the scroll closed the list")
      }

      /// R26: Return with the list open picks the highlighted row wherever the page is scrolled, as the web's menu does.
      @Test func return_picks_with_the_slash_line_scrolled_out_of_view() throws {
        let screen = try Screen.editing(longPage())
        let typedIn = try screen.focus(0)
        type("/h2", in: typedIn)
        #expect(screen.controller.caretList?.rows.map(\.title) == ["Heading 2"])
        try scrollTheSlashLineAway(screen, typedIn)
        let lines = try lineCount(screen)
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }

        typedIn.insertText("\n")
        _ = screen.list

        let first = try screen.blocks()[0]
        #expect(first.id == "p")
        #expect(first.type == "heading", "Return did nothing with the line out of view")
        #expect(first.props["level"]?.intValue == 2)
        #expect(InlineContent(first.content).plain == "")
        #expect(try lineCount(screen) == lines, "Return split the line")
        #expect(screen.controller.slash == nil)
        #expect(reports == 1)
      }

      /// The arrows and Escape in the same state: the highlight moves, Escape closes.
      @Test func the_arrows_and_escape_work_with_the_slash_line_scrolled_out_of_view() throws {
        let screen = try Screen.editing(longPage())
        let typedIn = try screen.focus(0)
        typedIn.insertText("/")
        #expect(highlighted(screen) == 0)
        try scrollTheSlashLineAway(screen, typedIn)

        #expect(try screen.takesKey(typedIn, down))
        try screen.press(typedIn, down)
        try screen.press(typedIn, down)
        #expect(highlighted(screen) == 2)
        try screen.press(typedIn, up)
        #expect(highlighted(screen) == 1)

        #expect(takesEscape(typedIn))
        try screen.press(typedIn, escape)
        #expect(screen.controller.slash == nil)
        #expect(screen.controller.caretList?.isHidden == true)
        #expect(typedIn.text == "/")
      }

      // MARK: after Escape

      /// Escape closed the list: typing on after the `/` keeps it closed; only a `/` typed anew opens it again.
      @Test func after_escape_typing_on_keeps_it_closed_and_a_new_slash_opens_it() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        type("/h", in: typedIn)
        #expect(isShown(screen))
        try screen.press(typedIn, escape)
        #expect(screen.controller.slash == nil)

        type("ead", in: typedIn)
        #expect(typedIn.text == "/head")
        #expect(screen.controller.slash == nil, "a letter after the `/` opened it again")
        #expect(screen.controller.caretList?.isHidden == true)

        typedIn.insertText(" ")
        typedIn.insertText("/")
        #expect(screen.controller.slash != nil, "a new `/` did not open it")
        #expect(isShown(screen))
        #expect(screen.controller.caretList?.rows.count == 9)
      }

      // MARK: the pick after a commit (Return calls `pickSlash` too)

      /// The system ended the marked text without telling the line: the pick still ends the composition, his words
      /// read first, then picked.
      @Test func a_pick_ends_a_composition_the_system_ended_silently() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        type("/h", in: typedIn)
        let panel = try #require(screen.controller.caretList)
        let index = try #require(panel.rows.firstIndex { $0.title == "Heading 2" })
        var events: [String] = []
        screen.controller.onChange = { _, _ in events.append("change") }
        screen.controller.onComposingChange = { events.append($0 ? "composing" : "done") }
        typedIn.setMarkedText("e", selectedRange: NSRange(location: 1, length: 0))
        // An edit of the text storage outside the input system takes the marked text away, and nothing is told.
        typedIn.textStorage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "")
        try #require(
          typedIn.markedTextRange == nil && screen.controller.isComposing, "the seam no longer reaches the state")

        screen.controller.pickSlash(index)

        #expect(!screen.controller.isComposing)
        #expect(events == ["composing", "change", "done", "change"])
        let first = try screen.blocks()[0]
        #expect(first.type == "heading")
        #expect(first.props["level"]?.intValue == 2)
        #expect(InlineContent(first.content).plain == "", "the pick removed /he whole")
      }

      /// The commit merged a change from outside that moved the `/`: the list closed, and nothing is picked from the
      /// offset it had (the page refuses a range that does not start at a `/`, `EditablePage.canPick`).
      @Test func a_commit_that_moved_the_slash_picks_nothing() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        type("/h", in: typedIn)
        let panel = try #require(screen.controller.caretList)
        let index = try #require(panel.rows.firstIndex { $0.title == "Heading 1" })
        typedIn.setMarkedText("e", selectedRange: NSRange(location: 1, length: 0))
        let moved = Document.write([
          block("p", "paragraph", text: "X/he"), block("w", "paragraph", text: "Call"),
          block("g", "bulletListItem", text: "Garden", children: [block("n", "paragraph", text: "Basil")]),
        ])
        screen.controller.replace(document: try #require(screen.controller.document), in: try makeWorkspace())
        screen.controller.mergeAfterComposing = { _, _, _ in moved }

        screen.controller.pickSlash(index)
        _ = screen.list

        #expect(!screen.controller.isComposing)
        let first = try screen.blocks()[0]
        #expect(first.type == "paragraph", "a pick from the offset the `/` had")
        #expect(InlineContent(first.content).plain == "X/he")
        #expect(screen.controller.slash == nil)
      }

      /// The commit made the query more than 3 longer than the last that listed something, which closes the list; the
      /// `/` is where it was, so the row he chose is picked, his committed words removed with the query (Ruling 10).
      @Test func a_commit_past_the_useful_length_still_picks() throws {
        let screen = try Screen.editing(keyPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        type("/h", in: typedIn)
        let panel = try #require(screen.controller.caretList)
        let index = try #require(panel.rows.firstIndex { $0.title == "Heading 1" })
        typedIn.setMarkedText("xyzw", selectedRange: NSRange(location: 4, length: 0))

        screen.controller.pickSlash(index)

        #expect(!screen.controller.isComposing)
        let first = try screen.blocks()[0]
        #expect(first.type == "heading")
        #expect(first.props["level"]?.intValue == 1)
        #expect(InlineContent(first.content).plain == "")
        #expect(screen.controller.slash == nil)
      }
    }
  }
#endif
