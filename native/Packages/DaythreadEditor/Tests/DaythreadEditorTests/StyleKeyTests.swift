#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// The style and block keys (§19.7's "Keys", D89, D90, D94, D97, Ruling 4, Ruling 12): ⇧⌘S and ⌘E toggle strike
    /// and code over a selection, ⌘B, ⌘I, ⌘U come through the system's own actions, and ⌥⌘0 to ⌥⌘3, ⇧⌘7 to ⇧⌘9 and ⌥⌘Q
    /// set the line's kind by the page's rules; each a key of the line's own, pressed as the system sends it.
    @MainActor
    @Suite struct StyleKeyTests {
      private enum Row: Int { case p, b, h, t }

      private func todo(_ id: String, _ text: String) -> Block {
        Block(
          id: id, type: "task",
          props: [
            "taskId": .string("editor-task:\(id)"), "role": .string("plan"), "planDate": .string("2026-10-22"),
          ],
          content: .array([run(text)]))
      }

      /// A paragraph `plain words`, a bullet, a heading of level 1 and a to-do.
      private func page() -> [Block] {
        [
          block("p", "paragraph", text: "plain words"), block("b", "bulletListItem", text: "a bullet"),
          block("h", "heading", ["level": .number("1")], text: "A heading"), todo("t", "a task"),
        ]
      }

      /// A block's runs as `words{style,…}`, the styles that are true in alphabetical order.
      private func runs(of found: Block?) -> [String] {
        guard case .array(let parts)? = found?.content else { return [] }
        return parts.map { part in
          guard case .object(let object) = part else { return "?" }
          let words = object["text"]?.stringValue ?? "?"
          guard case .object(let styles)? = object["styles"] else { return "\(words){}" }
          let on = styles.keys.filter { styles[$0]?.boolValue == true }.sorted()
          return "\(words){\(on.joined(separator: ","))}"
        }
      }

      private func blockNamed(_ id: String, on screen: Screen) throws -> Block? {
        try screen.blocks().first { $0.id == id }
      }

      private func focused(_ screen: Screen) throws -> LineTextView {
        try #require(screen.controller.focusedLine, "no line has the keyboard")
      }

      /// The eight block keys (Ruling 12), each with its style.
      private static let blockKeys: [(input: String, modifiers: UIKeyModifierFlags, style: LineStyle)] = [
        ("0", [.alternate, .command], .body), ("1", [.alternate, .command], .heading1),
        ("2", [.alternate, .command], .heading2), ("3", [.alternate, .command], .heading3),
        ("7", [.shift, .command], .numbered), ("8", [.shift, .command], .bullet),
        ("9", [.shift, .command], .todo), ("q", [.alternate, .command], .quote),
      ]

      @Test func the_style_keys_are_the_line_s_over_a_selection() throws {
        let screen = try Screen.editing(page())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.selectedRange = NSRange(location: 0, length: 5)
        #expect(try screen.takesKey(typedIn, "s", [.shift, .command]))
        #expect(try screen.takesKey(typedIn, "e", .command))

        typedIn.selectedRange = NSRange(location: 3, length: 0)
        #expect(try !screen.takesKey(typedIn, "s", [.shift, .command]), "⇧⌘S taken at an empty caret")
        #expect(try !screen.takesKey(typedIn, "e", .command), "⌘E taken at an empty caret")
      }

      @Test func command_shift_s_strikes_the_selection() throws {
        let screen = try Screen.editing(page())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.selectedRange = NSRange(location: 0, length: 5)

        try screen.press(typedIn, "s", [.shift, .command])

        #expect(runs(of: try blockNamed("p", on: screen)) == ["plain{strike}", " words{}"])
        #expect(try focused(screen).selectedRange == NSRange(location: 0, length: 5), "the selection kept")
        #expect(try focused(screen).text == "plain words")
      }

      @Test func command_e_codes_the_selection() throws {
        let screen = try Screen.editing(page())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.selectedRange = NSRange(location: 6, length: 5)

        try screen.press(typedIn, "e", .command)

        #expect(runs(of: try blockNamed("p", on: screen)) == ["plain {}", "words{code}"])
        #expect(try focused(screen).selectedRange == NSRange(location: 6, length: 5))
      }

      @Test func bold_through_the_system_s_action() throws {
        let screen = try Screen.editing(page())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.selectedRange = NSRange(location: 0, length: 5)
        #expect(typedIn.canPerformAction(#selector(UIResponderStandardEditActions.toggleBoldface(_:)), withSender: nil))

        typedIn.toggleBoldface(nil)
        #expect(runs(of: try blockNamed("p", on: screen)) == ["plain{bold}", " words{}"])

        try focused(screen).toggleBoldface(nil)
        #expect(runs(of: try blockNamed("p", on: screen)) == ["plain words{}"])
        #expect(try focused(screen).selectedRange == NSRange(location: 0, length: 5))
      }

      @Test func italic_and_underline_through_the_system_s_actions() throws {
        let screen = try Screen.editing(page())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.selectedRange = NSRange(location: 0, length: 5)

        typedIn.toggleItalics(nil)
        try focused(screen).toggleUnderline(nil)

        #expect(runs(of: try blockNamed("p", on: screen)) == ["plain{italic,underline}", " words{}"])
      }

      @Test func a_toggle_reports_once_and_empties_the_undo() throws {
        let screen = try Screen.editing(page())
        let typedIn = try screen.focus(Row.p.rawValue)
        let undoing = try #require(typedIn.undoManager)
        typedIn.insertText("x")
        #expect(screen.wait { undoing.canUndo && undoing.groupingLevel == 0 }, "the typed x left nothing to undo")
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }
        typedIn.selectedRange = NSRange(location: 0, length: 5)

        try screen.press(typedIn, "s", [.shift, .command])

        #expect(reports.count == 1)
        #expect(reports.last == screen.controller.document)
        #expect(runs(of: try blockNamed("p", on: screen)) == ["plain{strike}", " wordsx{}"])
        #expect(try focused(screen).undoManager?.canUndo == false, "the line's undo still holds the typing")
      }

      @Test func a_style_key_is_not_offered_while_he_composes() throws {
        let screen = try Screen.editing(page())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.selectedRange = NSRange(location: 0, length: 5)
        typedIn.setMarkedText("ni", selectedRange: NSRange(location: 0, length: 2))
        #expect(typedIn.markedTextRange != nil)
        #expect(typedIn.selectedRange.length > 0, "the marked words are selected")

        #expect(try !screen.takesKey(typedIn, "s", [.shift, .command]))
        #expect(try !screen.takesKey(typedIn, "e", .command))
        #expect(!typedIn.canPerformAction(#selector(UIResponderStandardEditActions.toggleBoldface(_:)), withSender: nil))
        for key in Self.blockKeys {
          #expect(try !screen.takesKey(typedIn, key.input, key.modifiers), "\(key.style) taken while he composes")
        }
      }

      @Test func the_block_keys_set_the_line_s_kind() throws {
        let screen = try Screen.editing(page())
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        try screen.focus(Row.p.rawValue, at: 3)

        try screen.press(try focused(screen), "2", [.alternate, .command])
        var made = try #require(try blockNamed("p", on: screen))
        #expect(made.type == "heading" && made.props["level"]?.intValue == 2)
        #expect(try focused(screen).rowID == "p" && focused(screen).selectedRange == NSRange(location: 3, length: 0))

        try screen.press(try focused(screen), "8", [.shift, .command])
        #expect(try blockNamed("p", on: screen)?.type == "bulletListItem")

        try screen.press(try focused(screen), "q", [.alternate, .command])
        #expect(try blockNamed("p", on: screen)?.type == "quote")

        try screen.press(try focused(screen), "9", [.shift, .command])
        made = try #require(try blockNamed("p", on: screen))
        #expect(made.type == "task")
        #expect(made.props["taskId"] == .string("editor-task:p"))
        #expect(InlineContent(made.content).plain == "plain words")

        try screen.focus(Row.b.rawValue)
        try screen.press(try focused(screen), "0", [.alternate, .command])
        #expect(try blockNamed("b", on: screen)?.type == "paragraph")
        #expect(reports == 5)
      }

      @Test func the_block_keys_are_the_line_s() throws {
        let screen = try Screen.editing(page())
        let typedIn = try screen.focus(Row.p.rawValue)
        for key in Self.blockKeys {
          #expect(try screen.takesKey(typedIn, key.input, key.modifiers), "\(key.style) not taken on a paragraph")
        }
      }

      @Test func a_block_key_keeps_the_page_s_rules() throws {
        let nested = Block(
          id: "top", type: "bulletListItem", props: [:], content: .array([run("top")]),
          children: [block("n", "bulletListItem", text: "nested")])
        let deep = block("h5", "heading", ["level": .number("5")], text: "Level five")
        let unlevelled = block("h0", "heading", text: "No level")
        let screen = try Screen.editing([nested] + page() + [deep, unlevelled])
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        let before = try #require(screen.controller.document)

        // D94: no heading in a nested line.
        let inNested = try screen.focus(1)
        #expect(inNested.rowID == "n")
        #expect(try !screen.takesKey(inNested, "1", [.alternate, .command]), "⌥⌘1 taken in a nested line")
        try screen.press(inNested, "1", [.alternate, .command])
        #expect(screen.controller.document?.utf8.elementsEqual(before.utf8) == true)

        // D90: a to-do turns into nothing; ⇧⌘9 names its own style, taken and doing nothing (Ruling 4).
        let inTask = try screen.focus(1 + 1 + Row.t.rawValue)
        #expect(inTask.rowID == "t")
        for key in Self.blockKeys where key.style != .todo {
          #expect(try !screen.takesKey(inTask, key.input, key.modifiers), "\(key.style) taken on a to-do")
          try screen.press(inTask, key.input, key.modifiers)
        }
        #expect(try screen.takesKey(inTask, "9", [.shift, .command]), "⇧⌘9 not taken on a to-do")
        try screen.press(inTask, "9", [.shift, .command])

        // Ruling 4: the line's own style is taken and does nothing.
        let inHeading = try screen.focus(1 + 1 + Row.h.rawValue)
        #expect(inHeading.rowID == "h")
        #expect(try screen.takesKey(inHeading, "1", [.alternate, .command]), "⌥⌘1 not taken on its own heading")
        try screen.press(inHeading, "1", [.alternate, .command])

        // Ruling 4's clamp: a heading of level 5 reads as Heading 3, and one with no level as Heading 1; each such key
        // names the line's own style and does nothing.
        let inDeep = try screen.focus(1 + 1 + 4)
        #expect(inDeep.rowID == "h5")
        #expect(try screen.takesKey(inDeep, "3", [.alternate, .command]), "⌥⌘3 not taken on a level-5 heading")
        try screen.press(inDeep, "3", [.alternate, .command])
        let inUnlevelled = try screen.focus(1 + 1 + 5)
        #expect(inUnlevelled.rowID == "h0")
        #expect(try screen.takesKey(inUnlevelled, "1", [.alternate, .command]), "⌥⌘1 not taken on a heading with no level")
        try screen.press(inUnlevelled, "1", [.alternate, .command])

        #expect(screen.controller.document?.utf8.elementsEqual(before.utf8) == true)
        #expect(reports == 0)
      }

      /// A block key with the `/` list open at the caret: pinned as the code does it (the kind set, the list read again
      /// after the redraw).
      @Test func a_block_key_with_the_slash_list_open() throws {
        let screen = try Screen.editing([block("e", "paragraph"), block("w", "paragraph", text: "Call")])
        let typedIn = try screen.focus(0)
        for character in "/he" { typedIn.insertText(String(character)) }
        let rowsBefore = screen.controller.caretList?.rows.map(\.title)
        #expect(screen.controller.slash != nil && screen.controller.caretList?.isHidden == false, "the list open")
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }

        try screen.press(typedIn, "2", [.alternate, .command])
        _ = screen.list

        let made = try #require(try blockNamed("e", on: screen))
        #expect(made.type == "heading" && made.props["level"]?.intValue == 2)
        #expect(InlineContent(made.content).plain == "/he")
        #expect(reports == 1)
        let caretIn = try focused(screen)
        #expect(caretIn.rowID == "e" && caretIn.selectedRange == NSRange(location: 3, length: 0))
        #expect(screen.controller.slash != nil, "the list closed")
        #expect(screen.controller.caretList?.isHidden == false)
        #expect(screen.controller.caretList?.rows.map(\.title) == rowsBefore)
      }

      @Test func a_block_key_reports_once_and_empties_the_undo() throws {
        let screen = try Screen.editing(page())
        let typedIn = try screen.focus(Row.p.rawValue)
        let undoing = try #require(typedIn.undoManager)
        typedIn.insertText("x")
        #expect(screen.wait { undoing.canUndo && undoing.groupingLevel == 0 }, "the typed x left nothing to undo")
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }

        try screen.press(typedIn, "2", [.alternate, .command])

        #expect(reports.count == 1)
        #expect(reports.last == screen.controller.document)
        #expect(try blockNamed("p", on: screen)?.type == "heading")
        #expect(try focused(screen).undoManager?.canUndo == false, "the line's undo still holds the typing")
      }

      @Test func a_block_key_while_he_composes_commits_first() throws {
        let screen = try Screen.editing(page())
        let typedIn = try screen.focus(Row.p.rawValue)
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }
        typedIn.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))

        // Straight to the line's action, as the Mac's menu reaches it: the composition is committed, then the kind set.
        try screen.press(typedIn, "2", [.alternate, .command])

        #expect(reports.count == 2)
        let committed = Document.blocks(try #require(reports.first))
        #expect(committed.first.map { InlineContent($0.content).plain } == "plain wordsni", "the commit first")
        let set = try #require(try blockNamed("p", on: screen))
        #expect(set.type == "heading" && InlineContent(set.content).plain == "plain wordsni")
      }

      /// The line's own style reads `.on` in a menu's command (the Mac's Format menu, Task 6), the others `.off`.
      @Test func the_line_s_own_style_is_checked() throws {
        let screen = try Screen.editing(page())
        let inHeading = try screen.focus(Row.h.rawValue)
        for style in LineStyle.allCases {
          let command = UICommand(
            title: style.title, action: #selector(LineTextView.setLineStyle(_:)), propertyList: style.rawValue)
          inHeading.validate(command)
          #expect(command.state == (style == .heading1 ? .on : .off), "\(style)")
        }
      }

      /// What Task 6 reads: each style's key (Step 1 (a)'s measured bindings decide what the Mac keeps, D99).
      @Test func the_keys_each_style_has() {
        #expect(StyleKeys.key(InlineStyle.bold) == StyleKey(input: "b", modifiers: .command, keptOnMac: true))
        #expect(StyleKeys.key(InlineStyle.strike) == StyleKey(input: "s", modifiers: [.shift, .command], keptOnMac: false))
        #expect(StyleKeys.key(InlineStyle.code) == StyleKey(input: "e", modifiers: .command, keptOnMac: false))
        #expect(StyleKeys.key(LineStyle.heading2) == StyleKey(input: "2", modifiers: [.alternate, .command], keptOnMac: true))
        #expect(StyleKeys.key(LineStyle.quote) == StyleKey(input: "q", modifiers: [.alternate, .command], keptOnMac: true))
        #expect(StyleKeys.key(LineStyle.todo) == StyleKey(input: "9", modifiers: [.shift, .command], keptOnMac: true))
        #expect(StyleKeys.action(.bold) == #selector(UIResponderStandardEditActions.toggleBoldface(_:)))
        #expect(StyleKeys.action(.strike) == #selector(LineTextView.toggleStrike(_:)))
      }
    }
  }
#endif
