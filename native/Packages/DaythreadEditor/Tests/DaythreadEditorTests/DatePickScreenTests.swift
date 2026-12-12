#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// The day the tests' page is of, and the app's today: a Thursday, never the device's.
  private let thursday = "2026-11-26"

  /// `p` a paragraph of `runs` (empty when nil), `w` `Call`, `t` a to-do `Pay ` of the to-do `k-pay`.
  private func pickPage(p runs: [JSONValue]? = nil) -> [Block] {
    [
      Block(id: "p", type: "paragraph", content: runs.map { .array($0) }, children: []),
      block("w", "paragraph", text: "Call"), block("t", "task", ["taskId": .string("k-pay")], text: "Pay "),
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

  extension OnScreen {
    /// A row of the `@` list picked: the line's `@query` becomes the date chip as the web writes it, drawn at once,
    /// the caret after it, the line's undo emptied, one report (§19.6, Rulings 6, 8 and 13, D97).
    @MainActor
    @Suite struct DatePickScreenTests {
      /// A day page of `thursday`, today `thursday`, the event ids `e1`, `e2`, … in turn.
      private func editing(_ blocks: [Block] = pickPage()) throws -> Screen {
        let screen = try Screen.editing(blocks, today: thursday)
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

      /// A tap on the row at `index`, as the list's delegate is asked for it: true when the row took it.
      @discardableResult
      private func tap(_ index: Int, on screen: Screen) throws -> Bool {
        let panel = try #require(screen.controller.caretList)
        let rowList = panel.list
        let at = IndexPath(item: index, section: 0)
        guard rowList.delegate?.collectionView?(rowList, shouldSelectItemAt: at) == true else { return false }
        rowList.delegate?.collectionView?(rowList, didSelectItemAt: at)
        return true
      }

      /// A tap on the row titled `title`.
      @discardableResult
      private func tap(_ title: String, on screen: Screen) throws -> Bool {
        let panel = try #require(screen.controller.caretList)
        let index = try #require(panel.rows.firstIndex { $0.title == title }, "no row \(title)")
        return try tap(index, on: screen)
      }

      /// The row's stored words (its `content`) as JSON.
      private func stored(_ id: String, on screen: Screen) throws -> String {
        let found = try #require(try screen.blocks().first { $0.id == id }, "no block \(id)")
        return JSON.write(try #require(found.content))
      }

      /// The labels of the pills in the words the row's cell was last given.
      private func pills(_ screen: Screen, _ item: Int) throws -> [String] {
        let rowCell = try #require(try screen.cell(item) as? LineBlockCell)
        return rowCell.words.runs.compactMap { $0.attributes[InlineDateChip.self] }.map(\.label)
      }

      private func isClosed(_ screen: Screen) -> Bool {
        screen.controller.dateList == nil && screen.controller.caretList.map(\.isHidden) != false
      }

      @Test func a_tap_on_tomorrow_makes_the_chip() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        let watch = KeyboardWatch(screen)
        type("@tomorrow", in: typedIn)
        #expect(screen.controller.caretList?.rows.map(\.title) == ["Fri, Nov 27"])
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }

        #expect(try tap(0, on: screen))

        #expect(try stored("p", on: screen) == "[\(chipJSON("e1", "2026-11-27")),\(plainSpace)]")
        #expect(typedIn.text == "\u{FFFC} ")
        #expect(typedIn.isFirstResponder)
        #expect(typedIn.selectedRange == NSRange(location: 2, length: 0))
        #expect(try pills(screen, Row.p.rawValue) == ["Tomorrow"])
        #expect(isClosed(screen))
        #expect(reports.count == 1)
        #expect(reports.last == screen.controller.document)
        _ = screen.wait(0.5) { false }
        #expect(watch.droppedWhileTyping == 0, "the keyboard went down")
        #expect(screen.holdsKeyboard)
        #expect(typedIn.selectedRange == NSRange(location: 2, length: 0), "the caret stayed after the chip")
      }

      /// Review Focus 1: the words the reading did not use stay after the chip, a space between.
      @Test func a_pick_keeps_the_rest_after_the_chip() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("@")
        // As an input method commits it: the two characters in one insertion.
        typedIn.insertText("明天")
        type("3pm", in: typedIn)
        #expect(screen.controller.caretList?.rows.map(\.title) == ["Fri, Nov 27"])

        #expect(try tap("Fri, Nov 27", on: screen))

        #expect(
          try stored("p", on: screen)
            == "[\(chipJSON("e1", "2026-11-27")),{\"type\":\"text\",\"text\":\" 3pm\",\"styles\":{}}]")
        #expect(typedIn.selectedRange == NSRange(location: 5, length: 0))
        #expect(isClosed(screen))
      }

      @Test func a_pick_before_words_adds_no_second_space() throws {
        let screen = try editing(pickPage(p: [run(" then")]))
        let typedIn = try screen.focus(Row.p.rawValue, at: 0)
        type("@fri", in: typedIn)

        #expect(try tap("Fri, Nov 27", on: screen))

        #expect(
          try stored("p", on: screen)
            == "[\(chipJSON("e1", "2026-11-27")),{\"type\":\"text\",\"text\":\" then\",\"styles\":{}}]")
        #expect(typedIn.selectedRange == NSRange(location: 1, length: 0))
      }

      @Test func a_pick_in_bold_words_adds_a_plain_space() throws {
        let screen = try editing(pickPage(p: [run("Call ", ["bold": .bool(true)])]))
        let typedIn = try screen.focus(Row.p.rawValue)
        type("@fri", in: typedIn)

        #expect(try tap("Fri, Nov 27", on: screen))

        #expect(
          try stored("p", on: screen)
            == "[{\"type\":\"text\",\"text\":\"Call \",\"styles\":{\"bold\":true}},\(chipJSON("e1", "2026-11-27")),\(plainSpace)]"
        )
        #expect(typedIn.selectedRange == NSRange(location: 7, length: 0))
      }

      @Test func a_pick_with_a_time() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        type("@tomorrow 3pm", in: typedIn)

        #expect(try tap(0, on: screen))

        #expect(try stored("p", on: screen) == "[\(chipJSON("e1", "2026-11-27", "15:00")),\(plainSpace)]")
        #expect(try pills(screen, Row.p.rawValue) == ["Tomorrow · 3 PM"])
      }

      @Test func a_chip_made_in_a_to_do() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.t.rawValue)
        type("@fri", in: typedIn)
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }

        #expect(try tap("Fri, Nov 27", on: screen))

        #expect(
          try stored("t", on: screen)
            == "[{\"type\":\"text\",\"text\":\"Pay \",\"styles\":{}},\(chipJSON("e1", "2026-11-27")),\(plainSpace)]")
        let todo = try #require(try screen.blocks().first { $0.id == "t" })
        #expect(todo.type == "task")
        #expect(todo.props["taskId"] == .string("k-pay"))
        #expect(typedIn.selectedRange == NSRange(location: 6, length: 0))
        #expect(reports == 1)
      }

      /// D97: the text view's own undo cannot put `@fri` back over the chip; typing after it can be undone.
      @Test func the_line_s_undo_is_cleared_after_a_chip() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        type("@fri", in: typedIn)
        let undoing = try #require(typedIn.undoManager)
        #expect(screen.wait { undoing.canUndo }, "the typed @fri left nothing to undo")

        #expect(try tap("Fri, Nov 27", on: screen))

        // The pick leaves nothing open (measured: no undo group, nothing to undo, and the same after 0.2 s of turns).
        #expect(!undoing.canUndo)
        #expect(undoing.groupingLevel == 0)
        typedIn.insertText("x")
        #expect(screen.wait { undoing.canUndo }, "typing after the chip left nothing to undo")
        // The typing's undo group stays open until the run loop ends the event: undone then, it is `x` alone.
        #expect(screen.wait { undoing.groupingLevel == 0 }, "the typing's undo group stayed open")
        undoing.undo()
        _ = screen.list
        #expect(try stored("p", on: screen) == "[\(chipJSON("e1", "2026-11-27")),\(plainSpace)]")
      }

      /// Ruling 4: the hint is no choice.
      @Test func the_hint_row_picks_nothing() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        type("@Nov", in: typedIn)
        #expect(screen.controller.dateList?.items == [.hint])
        let before = screen.controller.document
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }

        #expect(try !tap(0, on: screen), "the hint took the tap")
        #expect(!screen.controller.pickDate(0))

        #expect(screen.controller.document == before)
        #expect(screen.controller.dateList != nil)
        #expect(screen.controller.caretList?.isHidden == false)
        #expect(reports == 0)
        #expect(typedIn.text == "@Nov")
      }

      /// Ruling 6 (1f.2's Task 6 minor): a pick asked for while he composes commits first; a commit that leaves no
      /// date closes the list and picks nothing.
      @Test func a_pick_while_marked_commits_and_picks_nothing_when_the_commit_closed_it() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        type("@fri", in: typedIn)
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }
        typedIn.setMarkedText("x", selectedRange: NSRange(location: 1, length: 0))
        #expect(screen.controller.dateList?.items == [.hint], "while marked only the hint")

        #expect(!screen.controller.pickDate(0))

        #expect(reports.count == 1, "the commit's report alone")
        #expect(try screen.words()[Row.p.rawValue] == "@frix")
        #expect(reports.allSatisfy { !$0.contains("dateMention") })
        #expect(isClosed(screen))
        #expect(typedIn.markedTextRange == nil)
        #expect(!screen.controller.isComposing)
      }

      /// Ruling 3: while text is marked nothing can be picked, though the commit leaves a date: the commit is made and
      /// the list stays open on what it lists, for him to pick from.
      @Test func a_pick_on_the_hint_while_marked_commits_and_picks_nothing_when_a_date_is_left() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        type("@tomorro", in: typedIn)
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }
        typedIn.setMarkedText("w", selectedRange: NSRange(location: 1, length: 0))
        #expect(screen.controller.dateList?.items == [.hint], "while marked only the hint")

        #expect(!screen.controller.pickDate(0))

        #expect(reports.count == 1, "the commit's report alone")
        #expect(try screen.words()[Row.p.rawValue] == "@tomorrow")
        #expect(reports.allSatisfy { !$0.contains("dateMention") })
        #expect(typedIn.markedTextRange == nil)
        #expect(!screen.controller.isComposing)
        #expect(screen.controller.caretList?.rows.map(\.title) == ["Fri, Nov 27"])
        #expect(screen.controller.caretList?.isHidden == false)
      }

      /// Ruling 6: the row picked is read again from the words in the line at the pick, never kept from before.
      @Test func a_pick_reads_the_row_as_shown() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        type("@fri", in: typedIn)
        screen.controller.replace(
          document: Document.write(pickPage(p: [run("x")])), in: try makeWorkspace())
        _ = screen.list
        #expect(typedIn.text == "x")

        #expect(!screen.controller.pickDate(0))

        #expect(screen.controller.document?.contains("dateMention") == false)
        #expect(isClosed(screen))
      }

      /// Ruling 6 (the fix wave): words waiting to go in (a paste cleaned of its line breaks, `replaceSoon`) go in
      /// first, and when they change the row he picked, nothing is picked: the list stays open on the rows the words
      /// now read, reported once (the words'), and his next pick is from what he sees. `pick` is one way in.
      private func expectTheChangedRowRefused(
        _ pick: (Screen, LineTextView) throws -> Void, sourceLocation: SourceLocation = #_sourceLocation
      ) throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("@")
        let fourDays = ["Thu, Nov 26", "Fri, Nov 27", "Sat, Nov 28", "Sun, Nov 29"]
        #expect(screen.controller.caretList?.rows.map(\.title) == fourDays, sourceLocation: sourceLocation)
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }

        try pick(screen, typedIn)

        #expect(typedIn.text == "@tomorrow", sourceLocation: sourceLocation)
        #expect(screen.controller.document?.contains("dateMention") == false, sourceLocation: sourceLocation)
        #expect(reports.count == 1, "the words' report alone", sourceLocation: sourceLocation)
        #expect(screen.controller.dateList?.query == "tomorrow", sourceLocation: sourceLocation)
        #expect(screen.controller.caretList?.rows.map(\.title) == ["Fri, Nov 27"], sourceLocation: sourceLocation)
        #expect(screen.controller.caretList?.isHidden == false, sourceLocation: sourceLocation)
        #expect(typedIn.isFirstResponder, sourceLocation: sourceLocation)
      }

      /// The words `tomorrow` waiting after the `@`, as a cleaned paste leaves them.
      private func pasteTomorrowSoon(in line: LineTextView) {
        line.replaceSoon(NSRange(location: 1, length: 0), with: "tomorrow")
      }

      @Test func a_tap_on_a_row_the_waiting_words_change_picks_nothing() throws {
        try expectTheChangedRowRefused { screen, line throws in
          pasteTomorrowSoon(in: line)
          #expect(try tap(0, on: screen))
        }
      }

      @Test func return_on_a_row_the_waiting_words_change_picks_nothing() throws {
        try expectTheChangedRowRefused { screen, line throws in
          #expect(screen.controller.caretList?.highlighted == 0)
          pasteTomorrowSoon(in: line)
          let lineDelegate = try #require(line.delegate as? LineTextViewDelegate)
          #expect(lineDelegate.lineTextView(line, didPress: .returnKey), "Return went to the line")
        }
      }

      @Test func an_action_on_a_row_the_waiting_words_change_picks_nothing() throws {
        try expectTheChangedRowRefused { screen, line throws in
          let thursdayAction = try #require(line.accessibilityCustomActions?.first { $0.name == "Thu, Nov 26" })
          pasteTomorrowSoon(in: line)
          #expect(thursdayAction.actionHandler?(thursdayAction) == false)
        }
      }

      /// Nothing of the list is stored: no chip is written while he types the date, one once he picks it.
      @Test func nothing_is_stored_before_the_pick() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }
        type("@tomorrow", in: typedIn)
        #expect(screen.controller.dateList != nil)
        #expect(!reports.isEmpty)
        #expect(reports.allSatisfy { !$0.contains("dateMention") })

        #expect(try tap(0, on: screen))

        #expect(reports.last?.contains("dateMention") == true)
      }

      /// Ruling 13: each chip its own event, its id made at its pick.
      @Test func each_pick_makes_a_new_event_id() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        type("@fri", in: typedIn)
        #expect(try tap("Fri, Nov 27", on: screen))
        type("@tomorrow", in: typedIn)
        #expect(try tap("Fri, Nov 27", on: screen))

        #expect(
          try stored("p", on: screen)
            == "[\(chipJSON("e1", "2026-11-27")),\(plainSpace),\(chipJSON("e2", "2026-11-27")),\(plainSpace)]")
        #expect(typedIn.selectedRange == NSRange(location: 4, length: 0))
      }
    }
  }
#endif
