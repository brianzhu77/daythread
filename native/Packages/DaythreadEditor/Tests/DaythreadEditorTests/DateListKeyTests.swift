#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// The day the tests' page is of, and the app's today: a Thursday, never the device's.
  private let thursday = "2026-11-26"

  /// `p` an empty paragraph, `w` `Call`, `t` a to-do `Pay ` of the to-do `k-pay`.
  private func keyPage() -> [Block] {
    [
      block("p", "paragraph", text: nil), block("w", "paragraph", text: "Call"),
      block("t", "task", ["taskId": .string("k-pay")], text: "Pay "),
    ]
  }

  /// The rows a line takes in the list, in order.
  private enum Row: Int {
    case p, w, t
  }

  /// A chip as the web writes it (`chips/made.json`).
  private func chipJSON(_ eventId: String, _ date: String, _ time: String = "") -> String {
    #"{"type":"dateMention","props":{"eventId":"\#(eventId)","date":"\#(date)","time":"\#(time)"}}"#
  }

  private let plainSpace = #"{"type":"text","text":" ","styles":{}}"#

  private let up = UIKeyCommand.inputUpArrow
  private let down = UIKeyCommand.inputDownArrow
  private let escape = UIKeyCommand.inputEscape

  extension OnScreen {
    /// The open `@` list's keys (Rulings 3, 4 and 16, Review Focus 3): Return picks the highlighted date, ↑ and ↓ move
    /// among the date rows, Escape closes it and keeps the words; on the hint alone Return closes it and is the line's;
    /// with text marked every key is the input method's, and with no list every key is the line's.
    @MainActor
    @Suite struct DateListKeyTests {
      /// A day page of `thursday`, today `thursday`, the event ids `e1`, `e2`, … in turn.
      private func editing() throws -> Screen {
        let screen = try Screen.editing(keyPage(), today: thursday)
        var made = 0
        screen.controller.makeEventID = {
          made += 1
          return "e\(made)"
        }
        return screen
      }

      private func type(_ characters: String, in line: LineTextView) {
        for character in characters { line.insertText(String(character)) }
      }

      /// Every line of the page, nested ones included.
      private func lineCount(_ screen: Screen) throws -> Int {
        func count(_ blocks: [Block]) -> Int { blocks.reduce(0) { $0 + 1 + count($1.children) } }
        return count(try screen.blocks())
      }

      /// The row's stored words (its `content`) as JSON.
      private func stored(_ id: String, on screen: Screen) throws -> String {
        let found = try #require(try screen.blocks().first { $0.id == id }, "no block \(id)")
        return JSON.write(try #require(found.content))
      }

      private func highlighted(_ screen: Screen) -> Int? {
        screen.controller.caretList?.highlighted
      }

      /// The title of the highlighted row.
      private func highlightedTitle(_ screen: Screen) -> String? {
        guard let index = highlighted(screen), let rows = screen.controller.caretList?.rows,
          rows.indices.contains(index)
        else { return nil }
        return rows[index].title
      }

      /// The list is open and its rows shown.
      private func isShown(_ screen: Screen) -> Bool {
        screen.controller.dateList != nil && screen.controller.caretList.map { !$0.isHidden } == true
      }

      private func isClosed(_ screen: Screen) -> Bool {
        screen.controller.dateList == nil && screen.controller.caretList.map(\.isHidden) != false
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

      @Test func return_picks_the_highlighted_date_by_both_ways_in() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("@")
        #expect(isShown(screen))
        #expect(highlightedTitle(screen) == "Thu, Nov 26")
        let lines = try lineCount(screen)
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }

        typedIn.insertText("\n")

        #expect(try stored("p", on: screen) == "[\(chipJSON("e1", "2026-11-26")),\(plainSpace)]")
        #expect(try lineCount(screen) == lines, "Return split the line")
        #expect(isClosed(screen))
        #expect(reports == 1)
        #expect(typedIn.isFirstResponder)
        #expect(typedIn.selectedRange == NSRange(location: 2, length: 0))

        // A new empty paragraph after `Call`, then `@fri` and the keyboard's Return through the delegate.
        let call = try screen.focus(Row.w.rawValue)
        call.insertText("\n")
        _ = screen.list
        #expect(screen.wait { screen.controller.focusedLine?.rowID != "w" })
        let fresh = try #require(screen.controller.focusedLine)
        let made = try #require(fresh.rowID)
        type("@fri", in: fresh)
        #expect(isShown(screen))
        #expect(highlightedTitle(screen) == "Fri, Nov 27")
        let before = try lineCount(screen)

        #expect(
          fresh.delegate?.textView?(fresh, shouldChangeTextIn: NSRange(location: 4, length: 0), replacementText: "\n")
            == false)

        #expect(try stored(made, on: screen) == "[\(chipJSON("e2", "2026-11-27")),\(plainSpace)]")
        #expect(try lineCount(screen) == before, "Return split the line")
        #expect(isClosed(screen))
        #expect(fresh.isFirstResponder)
      }

      @Test func the_arrows_move_among_the_four_days_and_wrap() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("@")
        #expect(screen.controller.caretList?.rows.map(\.title) == [
          "Thu, Nov 26", "Fri, Nov 27", "Sat, Nov 28", "Sun, Nov 29",
        ])
        #expect(highlighted(screen) == 0)
        #expect(screen.controller.dateListIsShown(at: typedIn))
        let lineDelegate = try #require(typedIn.delegate as? LineTextViewDelegate)
        #expect(lineDelegate.lineTextViewListIsOpen(typedIn))

        #expect(try screen.takesKey(typedIn, down))
        try screen.press(typedIn, down)
        try screen.press(typedIn, down)
        #expect(highlighted(screen) == 2)
        #expect(typedIn.isFirstResponder, "the arrows took the caret out of the line")
        #expect(typedIn.text == "@")

        typedIn.insertText("\n")

        #expect(try stored("p", on: screen) == "[\(chipJSON("e1", "2026-11-28")),\(plainSpace)]")
        #expect(isClosed(screen))

        // ↑ from the first row wraps to the last; on the page's first line it is the list's, not the system's.
        typedIn.insertText("@")
        #expect(isShown(screen))
        #expect(highlighted(screen) == 0)
        #expect(try screen.takesKey(typedIn, up))
        try screen.press(typedIn, up)
        #expect(highlighted(screen) == 3)
        #expect(highlightedTitle(screen) == "Sun, Nov 29")
        #expect(screen.controller.caretList?.list.indexPathsForSelectedItems == [IndexPath(item: 3, section: 0)])
        #expect(typedIn.isFirstResponder)
      }

      /// Ruling 4: Return with only the hint shown closes the list and is the line's (the web's `keepTyping`).
      @Test func return_on_the_hint_closes_and_splits() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        type("@Nov", in: typedIn)
        #expect(screen.controller.dateList?.items == [.hint])
        #expect(highlighted(screen) == nil)

        typedIn.insertText("\n")

        #expect(screen.controller.dateList == nil)
        #expect(isClosed(screen))
        #expect(try screen.words() == ["@Nov", "", "Call", "Pay "])
        #expect(screen.controller.document?.contains("dateMention") == false)
      }

      /// The same through the keyboard's own path: the line's delegate told of Return (a hardware Return, or the
      /// software key's newline the line turns into a key), not only a typed newline.
      @Test func return_on_the_hint_through_the_line_s_key_closes_and_splits() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        type("@Nov", in: typedIn)
        #expect(screen.controller.dateList?.items == [.hint])
        #expect(highlighted(screen) == nil)
        let lineDelegate = try #require(typedIn.delegate as? LineTextViewDelegate)

        #expect(lineDelegate.lineTextView(typedIn, didPress: .returnKey), "the page did not take Return")

        #expect(screen.controller.dateList == nil)
        #expect(isClosed(screen))
        #expect(try screen.words() == ["@Nov", "", "Call", "Pay "])
        #expect(screen.controller.document?.contains("dateMention") == false)
      }

      @Test func escape_closes_and_keeps_the_words() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        type("@tom", in: typedIn)
        #expect(isShown(screen))
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }

        #expect(takesEscape(typedIn))
        try screen.press(typedIn, escape)

        #expect(isClosed(screen))
        #expect(typedIn.text == "@tom")
        #expect(try screen.words()[Row.p.rawValue] == "@tom")
        #expect(reports == 0, "Escape changed the page")
        #expect(typedIn.isFirstResponder)
        #expect(!hasEscape(typedIn))

        typedIn.insertText("\n")

        #expect(try screen.words() == ["@tom", "", "Call", "Pay "])
        #expect(screen.controller.document?.contains("dateMention") == false)
      }

      /// Review Focus 3 (Ruling 3): while he composes, ↑ ↓ Return and Escape are the input method's; Return commits his
      /// words and picks nothing.
      @Test func while_marked_the_keys_are_the_input_method_s() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("@")
        #expect(isShown(screen))
        typedIn.setMarkedText("m", selectedRange: NSRange(location: 1, length: 0))
        #expect(typedIn.markedTextRange != nil)
        #expect(screen.controller.dateList?.items == [.hint], "while marked only the hint")

        #expect(try !screen.takesKey(typedIn, down))
        #expect(try !screen.takesKey(typedIn, up))
        #expect(!hasEscape(typedIn), "an Escape command offered while text is marked")
        #expect(!takesEscape(typedIn))
        let lines = try lineCount(screen)

        typedIn.insertText("\n")

        #expect(typedIn.markedTextRange == nil)
        #expect(typedIn.text == "@m")
        #expect(try screen.words()[Row.p.rawValue] == "@m")
        #expect(screen.controller.document?.contains("dateMention") == false, "Return picked while he composed")
        #expect(try lineCount(screen) == lines, "Return split the line while he composed")
        #expect(isShown(screen))
        #expect(screen.controller.dateList?.items == [.hint])
      }

      @Test func backspacing_the_at_closes_and_return_splits_again() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("@")
        #expect(isShown(screen))

        typedIn.deleteBackward()
        #expect(isClosed(screen))
        #expect(!hasEscape(typedIn))

        typedIn.insertText("\n")

        #expect(try screen.words() == ["", "", "Call", "Pay "])
      }

      /// An `@` after a word opens no list (Ruling 1): Return splits, ↑ leaves the row, no Escape is offered.
      @Test func with_no_list_the_keys_are_the_line_s() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.w.rawValue)
        typedIn.insertText("@")
        #expect(typedIn.text == "Call@")
        #expect(screen.controller.dateList == nil)
        let lineDelegate = try #require(typedIn.delegate as? LineTextViewDelegate)
        #expect(!lineDelegate.lineTextViewListIsOpen(typedIn))
        #expect(!hasEscape(typedIn))

        #expect(try screen.takesKey(typedIn, up))
        try screen.press(typedIn, up)
        _ = screen.list
        #expect(try screen.line(Row.p.rawValue).isFirstResponder, "Up did not go to the row above")

        let called = try screen.focus(Row.w.rawValue)
        called.insertText("\n")

        #expect(try screen.words() == ["", "Call@", "", "Pay "])
      }
    }
  }
#endif
