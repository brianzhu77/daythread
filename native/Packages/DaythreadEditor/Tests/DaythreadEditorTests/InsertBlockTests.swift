#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// The day the tests' page is of, and the app's today.
  private let thursday = "2026-11-26"

  extension OnScreen {
    /// The bar's `+` (§19.7, D98, Rulings 1 to 3): the `/` list at the caret with nothing typed and no `/` inserted,
    /// its query read from the caret, off in a to-do and over a selection.
    @MainActor
    @Suite struct InsertBlockTests {
      /// The rows as listed: `p` `plain words`, a to-do `t`, an empty paragraph `e`.
      enum Row: Int { case p, t, e }

      private func insertPage(p words: String = "plain words") -> [Block] {
        [
          block("p", "paragraph", text: words), block("t", "task", text: "Pay"),
          block("e", "paragraph", text: nil),
        ]
      }

      /// The page drawn again from outside, as another device's save is.
      private func replace(_ blocks: [Block], on screen: Screen) throws {
        screen.controller.replace(document: Document.write(blocks), in: try makeWorkspace())
        _ = screen.list
      }

      private func barScreen(_ blocks: [Block]? = nil, width: CGFloat = 390, height: CGFloat = 844) throws -> Screen {
        let screen = try Screen.editing(blocks ?? insertPage(), width: width, height: height, today: thursday)
        screen.controller.barPlacement = .accessory
        return screen
      }

      private func shownBar(_ screen: Screen) -> FormattingBar { screen.controller.formattingBar }

      /// A bar item as a tap runs it, whether it shows on or off.
      private func tap(_ item: UIBarButtonItem) throws {
        try #require(item.primaryAction, "the item has no action").performWithSender(nil, target: nil)
      }

      /// A tap on the list's row titled `title`, as the list's delegate is asked for it: true when the row took it.
      @discardableResult
      private func pick(_ title: String, on screen: Screen) throws -> Bool {
        let panel = try #require(screen.controller.caretList)
        let index = try #require(panel.rows.firstIndex { $0.title == title }, "no row \(title)")
        let rowList = panel.list
        let at = IndexPath(item: index, section: 0)
        guard rowList.delegate?.collectionView?(rowList, shouldSelectItemAt: at) == true else { return false }
        rowList.delegate?.collectionView?(rowList, didSelectItemAt: at)
        return true
      }

      private func titles(_ screen: Screen) -> [String]? {
        screen.controller.caretList?.rows.map(\.title)
      }

      private func isShown(_ screen: Screen) -> Bool {
        screen.controller.slash != nil && screen.controller.caretList.map { !$0.isHidden } == true
      }

      private func isClosed(_ screen: Screen) -> Bool {
        screen.controller.slash == nil && screen.controller.caretList.map(\.isHidden) != false
      }

      /// The top-level blocks as `type words`, a heading with its level.
      private func outline(_ screen: Screen) throws -> [String] {
        try screen.blocks().map { found in
          let level = found.props["level"]?.intValue.map { " \($0)" } ?? ""
          return "\(found.type)\(level) \(InlineContent(found.content).plain)"
        }
      }

      @Test func plus_opens_the_list_with_nothing_typed_and_picks() throws {
        let screen = try barScreen()
        var spoken: [String] = []
        screen.controller.announce = { spoken.append($0) }
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        let typedIn = try screen.focus(Row.p.rawValue)
        #expect(shownBar(screen).insertItem.isEnabled, "+ off at the end of plain words")
        #expect(screen.controller.slash == nil)

        try tap(shownBar(screen).insertItem)

        let opened = try #require(screen.controller.slash, "+ opened no list")
        #expect(opened.opener == .button)
        #expect(opened.row == "p" && opened.trigger == 11 && opened.query == "")
        #expect(typedIn.text == "plain words", "+ wrote in the line")
        #expect(try screen.words()[Row.p.rawValue] == "plain words")
        #expect(isShown(screen))
        #expect(titles(screen) == SlashList.all.map(\.title))
        #expect(titles(screen)?.count == 9)
        #expect(spoken == ["9 choices"])
        #expect(reports == 0, "+ reported a change")
        #expect(typedIn.isFirstResponder, "the line kept the keyboard")

        #expect(try pick("Heading 2", on: screen))

        #expect(try outline(screen) == ["paragraph plain words", "heading 2 ", "task Pay", "paragraph "])
        #expect(reports == 1)
        #expect(isClosed(screen))
        #expect(screen.wait { screen.controller.focusedLine.map { $0.rowID != "p" && $0.rowID != nil } == true })
      }

      /// Ruling 1: the query starts at the caret, so the first letter filters and the pick removes it.
      @Test func typing_after_plus_filters_from_the_first_letter() throws {
        let screen = try barScreen()
        let typedIn = try screen.focus(Row.p.rawValue)
        try tap(shownBar(screen).insertItem)

        typedIn.insertText("h")

        #expect(screen.controller.slash?.query == "h")
        #expect(titles(screen) == SlashList.items(query: "h").map(\.title))
        #expect(titles(screen) == ["Heading 2", "Heading 1", "Heading 3", "Body", "Separator"])
        #expect(try pick("Heading 2", on: screen))
        #expect(try outline(screen) == ["paragraph plain words", "heading 2 ", "task Pay", "paragraph "])
        #expect(isClosed(screen))
      }

      /// Ruling 3: Backspace past where `+` opened it closes the list, as past a typed `/`.
      @Test func backspace_past_plus_closes_the_list() throws {
        let screen = try barScreen()
        let typedIn = try screen.focus(Row.p.rawValue)
        try tap(shownBar(screen).insertItem)
        typedIn.insertText("h")

        typedIn.deleteBackward()
        #expect(isShown(screen), "the query emptied lists all nine")
        #expect(titles(screen) == SlashList.all.map(\.title))

        typedIn.deleteBackward()
        #expect(typedIn.text == "plain word")
        #expect(isClosed(screen))
      }

      /// D98 and Ruling 2: off in a to-do and over a selection; the selection is read with each change, a selection
      /// made right after a keystroke too; and `+` itself refuses both, whatever the item shows.
      @Test func plus_is_off_in_a_to_do_and_over_a_selection() throws {
        let screen = try barScreen()
        let shown = shownBar(screen)
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }

        let todo = try screen.focus(Row.t.rawValue)
        #expect(!shown.insertItem.isEnabled, "+ on in a to-do")
        #expect(screen.controller.barState?.canInsert == false)
        try tap(shown.insertItem)
        #expect(screen.controller.slash == nil, "+ opened the list in a to-do")
        #expect(!screen.controller.openSlashFromButton(in: todo))
        #expect(screen.controller.slash == nil)

        let typedIn = try screen.focus(Row.p.rawValue)
        #expect(shown.insertItem.isEnabled, "+ off at the end of plain words")
        typedIn.insertText("x")
        typedIn.selectedRange = NSRange(location: 0, length: 5)
        #expect(!shown.insertItem.isEnabled, "+ on over the selection made right after typing")
        #expect(screen.controller.barState?.canInsert == false)
        try tap(shown.insertItem)
        #expect(screen.controller.slash == nil, "+ opened the list over a selection")
        #expect(typedIn.selectedRange == NSRange(location: 0, length: 5), "+ changed the selection")

        // A stale item, shown on over the selection: `+` still refuses.
        let selected = try #require(screen.controller.barState)
        var stale = selected
        stale.canInsert = true
        shown.show(stale)
        #expect(shown.insertItem.isEnabled)
        try tap(shown.insertItem)
        #expect(screen.controller.slash == nil, "a stale + opened the list over a selection")
        shown.show(selected)

        typedIn.selectedRange = NSRange(location: 12, length: 0)
        #expect(shown.insertItem.isEnabled, "+ off with the selection collapsed")
        #expect(reports == 1, "only the typed x is reported")
      }

      /// While text is marked the line's words are not read, so a selection made then is not followed by a read of
      /// them: the selection alone turns `+` off and on (Ruling 2).
      @Test func a_selection_while_he_composes_turns_plus_off_and_on() throws {
        let screen = try barScreen()
        let shown = shownBar(screen)
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.setMarkedText("nihao", selectedRange: NSRange(location: 5, length: 0))
        #expect(typedIn.markedTextRange != nil && typedIn.text != typedIn.syncedText)
        #expect(shown.insertItem.isEnabled, "+ off at the caret while he composes")

        typedIn.selectedRange = NSRange(location: 11, length: 3)
        #expect(typedIn.markedTextRange != nil, "the selection ended the composition")
        #expect(!shown.insertItem.isEnabled, "+ on over a selection made while he composes")
        #expect(screen.controller.barState?.canInsert == false)

        typedIn.selectedRange = NSRange(location: 16, length: 0)
        #expect(shown.insertItem.isEnabled, "+ off with the selection collapsed while he composes")
      }

      /// Ruling 3: `+` closes the `@` list first, then opens the `/` list at the caret.
      @Test func plus_closes_the_date_list_first() throws {
        let screen = try barScreen()
        let typedIn = try screen.focus(Row.e.rawValue)
        typedIn.insertText("@")
        #expect(screen.controller.dateList != nil, "@ opened no list")

        try tap(shownBar(screen).insertItem)

        #expect(screen.controller.dateList == nil, "the @ list still open")
        let opened = try #require(screen.controller.slash, "+ opened no list")
        #expect(opened.opener == .button && opened.row == "e" && opened.trigger == 1)
        #expect(isShown(screen))
        #expect(titles(screen) == SlashList.all.map(\.title))
        #expect(typedIn.text == "@")
      }

      /// His composition is committed and reported first; the list opens after the committed words.
      @Test func plus_commits_his_composition_first() throws {
        let screen = try barScreen()
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))
        #expect(typedIn.markedTextRange != nil)

        try tap(shownBar(screen).insertItem)

        #expect(typedIn.markedTextRange == nil, "still composing")
        #expect(reports.count == 1)
        let committed = Document.blocks(try #require(reports.first)).first { $0.id == "p" }
        #expect(committed.map { InlineContent($0.content).plain } == "plain wordsni")
        let opened = try #require(screen.controller.slash, "+ opened no list")
        #expect(opened.opener == .button && opened.trigger == 13)
        #expect(isShown(screen))
      }

      /// Aa with the list from `+` open: the line takes the kind and the list stays on its rows, as a block key keeps
      /// a typed `/`'s list.
      @Test func aa_with_the_list_from_plus_open_keeps_it() throws {
        let screen = try barScreen()
        let typedIn = try screen.focus(Row.p.rawValue)
        try tap(shownBar(screen).insertItem)
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        let state = try #require(screen.controller.barState)
        let heading = try #require(
          shownBar(screen).lineStyleMenu(for: state).children.compactMap { $0 as? UIAction }.first {
            $0.title == "Heading 2"
          })

        heading.performWithSender(nil, target: nil)
        _ = screen.list

        #expect(try outline(screen).first == "heading 2 plain words")
        #expect(reports == 1)
        #expect(screen.controller.focusedLine === typedIn || screen.controller.focusedLine?.rowID == "p")
        #expect(screen.controller.slash?.opener == .button && screen.controller.slash?.trigger == 11)
        #expect(isShown(screen), "the list closed")
        #expect(titles(screen) == SlashList.all.map(\.title))
      }

      // MARK: the list's anchor (the fix round)

      /// Words put before where `+` opened the list, from outside: the list closes, as a typed list closes when its `/`
      /// moved; nothing he did not type after `+` is ever picked away.
      @Test func words_put_before_the_list_from_outside_close_it() throws {
        let screen = try barScreen()
        let typedIn = try screen.focus(Row.p.rawValue)
        try tap(shownBar(screen).insertItem)
        typedIn.insertText("h")
        #expect(isShown(screen))

        try replace(insertPage(p: "a plain wordsh"), on: screen)

        #expect(typedIn.text == "a plain wordsh")
        #expect(isClosed(screen), "the list open on \(String(describing: screen.controller.slash?.query))")
        #expect(screen.controller.pickSlash(0) == false)
        #expect(try screen.words()[Row.p.rawValue] == "a plain wordsh")
      }

      /// Words after the caret changed from outside, the words before the list's start the same: the list stays on
      /// what he typed after `+`, which is all a pick removes.
      @Test func words_after_the_caret_changed_from_outside_keep_it() throws {
        let screen = try barScreen()
        let typedIn = try screen.focus(Row.p.rawValue, at: 5)
        try tap(shownBar(screen).insertItem)
        typedIn.insertText("h")
        #expect(screen.controller.slash?.query == "h" && screen.controller.slash?.trigger == 5)

        try replace(insertPage(p: "plainh words!"), on: screen)

        #expect(typedIn.text == "plainh words!")
        #expect(typedIn.selectedRange == NSRange(location: 6, length: 0), "the caret moved")
        #expect(isShown(screen))
        #expect(screen.controller.slash?.query == "h")
        #expect(try pick("Heading 2", on: screen))
        #expect(try outline(screen) == ["paragraph plain words!", "heading 2 ", "task Pay", "paragraph "])
      }

      @Test func the_line_removed_from_outside_closes_it() throws {
        let screen = try barScreen()
        let typedIn = try screen.focus(Row.p.rawValue)
        try tap(shownBar(screen).insertItem)
        typedIn.insertText("h")

        try replace(Array(insertPage().dropFirst()), on: screen)

        #expect(isClosed(screen))
        #expect(try outline(screen) == ["task Pay", "paragraph "])
      }

      /// His own words before the list's start replaced (an input method's replacement): the caret goes to the end of
      /// the replacement, before the list's start, and the list closes. A paste or a deletion that reaches before the
      /// list's start moves the caret there too, or needs a selection, which closes it first.
      @Test func words_he_changes_before_the_list_close_it() throws {
        let screen = try barScreen()
        let typedIn = try screen.focus(Row.p.rawValue)
        try tap(shownBar(screen).insertItem)
        typedIn.insertText("h")
        let start = typedIn.beginningOfDocument
        let afterPlain = try #require(typedIn.position(from: start, offset: 5))
        let plain = try #require(typedIn.textRange(from: start, to: afterPlain))

        typedIn.replace(plain, withText: "PLAIN")

        #expect(typedIn.text == "PLAIN wordsh")
        #expect(typedIn.selectedRange.location < 11)
        #expect(isClosed(screen), "the list open on \(String(describing: screen.controller.slash?.query))")
      }

      /// The words before the list's start are compared in UTF-16 units, an emoji (two) and a chip (one) among them:
      /// the pick removes only what he typed; another emoji put in from outside closes the list.
      @Test func an_emoji_and_a_chip_before_the_list() throws {
        let chip: JSONValue = .object([
          "type": .string("dateMention"),
          "props": .object(["eventId": .string("e-dec"), "date": .string("2026-12-01"), "time": .string("")]),
        ])
        func page(_ face: String) -> [Block] {
          [Block(id: "p", type: "paragraph", content: .array([run("\(face) "), chip, run(" x")]), children: [])]
            + insertPage().dropFirst()
        }
        let screen = try barScreen(page("😀"))
        let typedIn = try screen.focus(Row.p.rawValue)
        #expect((typedIn.text as NSString).length == 6)
        try tap(shownBar(screen).insertItem)
        typedIn.insertText("h")
        #expect(screen.controller.slash?.trigger == 6 && screen.controller.slash?.query == "h")

        try replace(page("😃"), on: screen)
        #expect(isClosed(screen), "another emoji before the list kept it open")

        let again = try screen.focus(Row.p.rawValue)
        #expect(again.text.hasPrefix("😃") && again.selectedRange.location == 6)
        try tap(shownBar(screen).insertItem)
        again.insertText("h")
        #expect(try pick("Heading 2", on: screen))
        let first = try #require(try screen.blocks().first)
        #expect(InlineContent(first.content).plain.hasSuffix(" x"), "the pick took more than the h")
        #expect(try outline(screen).dropFirst().first == "heading 2 ")
      }

      // MARK: pins

      /// Crossing 900 points with a list from `+` open: placed again as a typed list is, the opener, trigger and
      /// query kept.
      @Test func the_list_from_plus_across_900_points() throws {
        let screen = try barScreen(width: 1024, height: 768)
        screen.window.traitOverrides.horizontalSizeClass = .regular
        #expect(screen.wait { screen.list.traitCollection.horizontalSizeClass == .regular })
        let typedIn = try screen.focus(Row.p.rawValue)
        try tap(shownBar(screen).insertItem)
        typedIn.insertText("h")
        let before = try #require(screen.controller.slash)
        let placements = screen.controller.caretListPlacements
        let rowsBefore = titles(screen)

        screen.window.frame = CGRect(x: 0, y: 0, width: 390, height: 768)
        screen.window.traitOverrides.horizontalSizeClass = .compact
        #expect(screen.wait { screen.list.bounds.width == 390 })
        _ = screen.list

        #expect(screen.controller.caretListPlacements > placements, "not placed again")
        #expect(screen.controller.slash == before)
        #expect(screen.controller.slash?.opener == .button)
        #expect(isShown(screen))
        #expect(titles(screen) == rowsBefore)
        let panel = try #require(screen.controller.caretList)
        let shownFrame = panel.convert(panel.bounds, to: screen.window)
        #expect(shownFrame.minX >= 10 && shownFrame.maxX <= 380, "the panel \(shownFrame) not inside the narrow window")
      }

      /// Escape closes a list from `+` and keeps the words.
      @Test func escape_closes_the_list_from_plus_and_keeps_the_words() throws {
        let screen = try barScreen()
        let typedIn = try screen.focus(Row.p.rawValue)
        try tap(shownBar(screen).insertItem)
        typedIn.insertText("h")
        typedIn.insertText("e")
        #expect(isShown(screen))
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }

        try screen.press(typedIn, UIKeyCommand.inputEscape)

        #expect(isClosed(screen))
        #expect(typedIn.text == "plain wordshe")
        #expect(try screen.words()[Row.p.rawValue] == "plain wordshe")
        #expect(reports == 0)
        #expect(typedIn.isFirstResponder)
      }

      /// A `/` typed after `+` is a letter of the `+` list's query (no second list): it lists nothing, so the list is
      /// hidden with its keys the line's, nothing can be picked, and it closes at the fourth character past the last
      /// query that listed something (Ruling 3's rule, unchanged).
      @Test func a_slash_typed_after_plus() throws {
        let screen = try barScreen()
        let typedIn = try screen.focus(Row.p.rawValue)
        try tap(shownBar(screen).insertItem)

        typedIn.insertText("/")

        let opened = try #require(screen.controller.slash)
        #expect(opened.opener == .button && opened.trigger == 11 && opened.query == "/")
        #expect(opened.items.isEmpty)
        #expect(screen.controller.caretList?.isHidden == true)
        #expect(screen.controller.pickSlash(0) == false)
        for character in "hea" { typedIn.insertText(String(character)) }
        #expect(screen.controller.slash == nil, "open on \(String(describing: screen.controller.slash?.query))")
        #expect(typedIn.text == "plain words/hea")
      }
    }
  }
#endif
