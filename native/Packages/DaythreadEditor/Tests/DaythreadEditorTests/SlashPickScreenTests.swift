#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// `p` a paragraph (empty unless `words`), `w` `Call`, `g` a bullet `Garden` with `n` `Basil` nested under it.
  private func pickPage(p words: String? = nil) -> [Block] {
    [
      block("p", "paragraph", text: words), block("w", "paragraph", text: "Call"),
      block("g", "bulletListItem", text: "Garden", children: [block("n", "paragraph", text: "Basil")]),
    ]
  }

  /// The rows a line takes in the list, in order.
  private enum Row: Int {
    case p, w, g, n
  }

  private let today = "2026-11-26"

  extension OnScreen {
    /// A row of the `/` list picked by a tap: the page changes as the pick says, once, and the caret goes where the
    /// pick put it (§19.5, Ruling 10, D97).
    @MainActor
    @Suite struct SlashPickScreenTests {
      private func type(_ characters: String, in line: LineTextView) {
        for character in characters { line.insertText(String(character)) }
      }

      /// A tap on the row titled `title`, as the list's delegate is asked for it: true when the row took it.
      @discardableResult
      private func tap(_ title: String, on screen: Screen) throws -> Bool {
        let panel = try #require(screen.controller.caretList)
        let index = try #require(panel.rows.firstIndex { $0.title == title }, "no row \(title)")
        let rowList = panel.list
        let at = IndexPath(item: index, section: 0)
        guard rowList.delegate?.collectionView?(rowList, shouldSelectItemAt: at) == true else { return false }
        rowList.delegate?.collectionView?(rowList, didSelectItemAt: at)
        return true
      }

      /// The line holding the caret, once there is one in the row `id`.
      private func caretLine(in id: String, on screen: Screen) throws -> LineTextView {
        #expect(screen.wait { screen.controller.focusedLine?.rowID == id }, "the caret is not in \(id)")
        return try #require(screen.controller.focusedLine)
      }

      private func isClosed(_ screen: Screen) -> Bool {
        screen.controller.slash == nil && screen.controller.caretList?.isHidden == true
      }

      @Test func a_tap_on_heading_2_turns_an_empty_line() throws {
        let screen = try Screen.editing(pickPage(), today: today)
        try screen.focus(Row.p.rawValue).insertText("/")
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }

        #expect(try tap("Heading 2", on: screen))

        let first = try screen.blocks()[0]
        #expect(first.id == "p")
        #expect(first.type == "heading")
        #expect(first.props["level"]?.intValue == 2)
        #expect(InlineContent(first.content).plain == "")
        let caretIn = try caretLine(in: "p", on: screen)
        #expect(caretIn.isFirstResponder)
        #expect(caretIn.selectedRange == NSRange(location: 0, length: 0))
        #expect(isClosed(screen))
        #expect(reports.count == 1)
        #expect(reports.last == screen.controller.document)
      }

      @Test func a_pick_in_a_line_with_words_keeps_them_and_puts_the_line_after() throws {
        let screen = try Screen.editing(pickPage(p: "Call "), today: today)
        let typedIn = try screen.focus(Row.p.rawValue)
        let watch = KeyboardWatch(screen)
        type("/h2", in: typedIn)
        #expect(screen.controller.caretList?.rows.map(\.title) == ["Heading 2"])

        #expect(try tap("Heading 2", on: screen))

        let blocks = try screen.blocks()
        #expect(try screen.words().prefix(2) == ["Call ", ""])
        #expect(blocks[0].id == "p" && blocks[0].type == "paragraph")
        #expect(blocks[1].type == "heading")
        #expect(blocks[1].props["level"]?.intValue == 2)
        let caretIn = try caretLine(in: blocks[1].id, on: screen)
        #expect(caretIn.selectedRange == NSRange(location: 0, length: 0))
        #expect(isClosed(screen))
        _ = screen.wait(0.5) { false }
        #expect(watch.droppedWhileTyping == 0, "the keyboard went down")
        #expect(screen.holdsKeyboard)
      }

      @Test func a_task_picked_makes_a_to_do_of_the_day() throws {
        let screen = try Screen.editing(pickPage(), today: today)
        try screen.focus(Row.p.rawValue).insertText("/")

        #expect(try tap("Task", on: screen))

        let first = try screen.blocks()[0]
        #expect(first.id == "p")
        #expect(first.type == "task")
        #expect(first.props["taskId"] == .string("editor-task:p"))
        #expect(first.props["planDate"] == .string(today))
        #expect(InlineContent(first.content).plain == "")
        let caretIn = try caretLine(in: "p", on: screen)
        #expect(caretIn.selectedRange == NSRange(location: 0, length: 0))
        #expect(isClosed(screen))
      }

      @Test func a_separator_picked_puts_the_caret_below() throws {
        let screen = try Screen.editing(pickPage(), today: today)
        try screen.focus(Row.p.rawValue).insertText("/")

        #expect(try tap("Separator", on: screen))

        let blocks = try screen.blocks()
        #expect(blocks.map(\.type).prefix(3) == ["divider", "paragraph", "paragraph"])
        #expect(try screen.words()[1...2] == ["", "Call"])
        #expect(blocks[2].id == "w")
        let caretIn = try caretLine(in: blocks[1].id, on: screen)
        #expect(caretIn.selectedRange == NSRange(location: 0, length: 0))
        #expect(isClosed(screen))
      }

      @Test func a_tap_while_he_composes_commits_then_picks() throws {
        let screen = try Screen.editing(pickPage(), today: today)
        let typedIn = try screen.focus(Row.p.rawValue)
        type("/h", in: typedIn)
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }
        typedIn.setMarkedText("e", selectedRange: NSRange(location: 1, length: 0))
        #expect(typedIn.markedTextRange != nil)
        #expect(reports.isEmpty, "nothing is read while text is marked")

        #expect(try tap("Heading 1", on: screen))

        #expect(reports.count == 2)
        let committed = Document.blocks(try #require(reports.first))
        #expect(committed.first.map { InlineContent($0.content).plain } == "/he", "the commit first")
        let picked = Document.blocks(try #require(reports.last))
        #expect(picked.first?.type == "heading")
        #expect(picked.first?.props["level"]?.intValue == 1)
        #expect(picked.first.map { InlineContent($0.content).plain } == "", "the pick removed /he whole")
        let caretIn = try caretLine(in: "p", on: screen)
        #expect(caretIn.markedTextRange == nil)
        #expect(caretIn.selectedRange == NSRange(location: 0, length: 0))
        #expect(!screen.controller.isComposing)
        #expect(isClosed(screen))
      }

      @Test func a_refused_row_picks_nothing() throws {
        let screen = try Screen.editing(pickPage(), today: today)
        try screen.focus(Row.n.rawValue).insertText("/")
        let before = screen.controller.document
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        let panel = try #require(screen.controller.caretList)
        let index = try #require(panel.rows.firstIndex { $0.title == "Heading 2" })

        #expect(try !tap("Heading 2", on: screen), "the refused row took the tap")
        screen.controller.pickSlash(index)

        #expect(screen.controller.document == before)
        #expect(reports == 0)
        #expect(screen.controller.slash != nil)
        #expect(screen.controller.caretList?.isHidden == false)
        #expect(try screen.line(Row.n.rawValue).text == "Basil/")
      }

      @Test func the_line_s_undo_is_cleared_after_a_pick() throws {
        let screen = try Screen.editing(pickPage(p: "Call "), today: today)
        let typedIn = try screen.focus(Row.p.rawValue)
        type("/h2", in: typedIn)

        #expect(try tap("Heading 2", on: screen))

        let made = try screen.blocks()[1].id
        let caretIn = try caretLine(in: made, on: screen)
        #expect(caretIn.undoManager?.canUndo == false)
        #expect(typedIn.undoManager?.canUndo == false)
      }
    }
  }
#endif
