#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// `p` an empty paragraph, `w` `Call`, `g` a bullet `Garden` with `n` `Basil` nested under it.
  private func accessPage() -> [Block] {
    [
      block("p", "paragraph", text: nil), block("w", "paragraph", text: "Call"),
      block("g", "bulletListItem", text: "Garden", children: [block("n", "paragraph", text: "Basil")]),
    ]
  }

  /// The rows a line takes in the list, in order.
  private enum Row: Int {
    case p, w, g, n
  }

  private let slashTitles = SlashList.all.map(\.title)

  /// Every label under `view`, depth first.
  @MainActor
  private func labels(in view: UIView) -> [UILabel] {
    ((view as? UILabel).map { [$0] } ?? []) + view.subviews.flatMap { labels(in: $0) }
  }

  /// The list's cell for `index`, scrolled into the panel first: cells out of view are not made.
  @MainActor
  private func rowCell(_ panel: CaretList, _ index: Int) throws -> UICollectionViewCell {
    let rowList = panel.list
    let indexPath = IndexPath(item: index, section: 0)
    rowList.scrollToItem(at: indexPath, at: .centeredVertically, animated: false)
    rowList.layoutIfNeeded()
    return try #require(rowList.cellForItem(at: indexPath), "no cell for row \(index)")
  }

  /// The rows as drawn: the list's content height once every row has been laid out.
  @MainActor
  private func drawnRowsHeight(_ panel: CaretList) throws -> CGFloat {
    for index in panel.rows.indices { _ = try rowCell(panel, index) }
    let rowList = panel.list
    rowList.setContentOffset(CGPoint(x: 0, y: -rowList.adjustedContentInset.top), animated: false)
    rowList.layoutIfNeeded()
    return rowList.contentSize.height
  }

  /// Where the web's rule puts the panel, from the inputs read off the screen, in the visible bounds' coordinates.
  @MainActor
  private func webPlacement(_ screen: Screen, _ panel: CaretList, _ slashLine: LineTextView, rowsHeight: CGFloat)
    throws -> CGRect
  {
    let page = screen.list
    let offset = page.contentOffset
    let top = page.adjustedContentInset.top
    let range = NSRange(location: 0, length: slashLine.selectedRange.location)
    let start = try #require(slashLine.position(from: slashLine.beginningOfDocument, offset: range.location))
    let end = try #require(slashLine.position(from: start, offset: range.length))
    let span = try #require(slashLine.textRange(from: start, to: end))
    let union = slashLine.selectionRects(for: span).map(\.rect).filter { !$0.isNull }.reduce(CGRect.null) {
      $0.union($1)
    }
    let anchor = slashLine.convert(union, to: page).offsetBy(dx: -offset.x, dy: -offset.y)
    return CaretListPlacement.frame(
      rows: panel.rows.count, rowHeight: panel.rowHeight, rowsHeight: rowsHeight,
      accessibilitySizes: page.traitCollection.preferredContentSizeCategory.isAccessibilityCategory, anchor: anchor,
      bounds: CGRect(x: 0, y: top, width: page.bounds.width, height: page.bounds.height - top),
      keyboardTop: page.keyboardLayoutGuide.layoutFrame.minY - offset.y, rightToLeft: false)
  }

  /// The panel's frame in the visible bounds' coordinates.
  @MainActor
  private func shownFrame(_ screen: Screen, _ panel: CaretList) -> CGRect {
    let offset = screen.list.contentOffset
    return panel.frame.offsetBy(dx: -offset.x, dy: -offset.y)
  }

  private func near(_ one: CGRect, _ other: CGRect) -> Bool {
    abs(one.minX - other.minX) <= 0.5 && abs(one.minY - other.minY) <= 0.5 && abs(one.width - other.width) <= 0.5
      && abs(one.height - other.height) <= 0.5
  }

  /// No title is cut: each drawn cell's title label holds its words at its width, inside its cell.
  @MainActor
  private func expectNoTitleCut(_ panel: CaretList, _ index: Int) throws {
    let cell = try rowCell(panel, index)
    let title = panel.rows[index].title
    let label = try #require(labels(in: cell.contentView).first { $0.text == title }, "\(title)'s label")
    let wanted = label.sizeThatFits(CGSize(width: label.bounds.width, height: .greatestFiniteMagnitude)).height
    #expect(wanted <= label.bounds.height + 0.5, "\(title) is cut: \(wanted) in \(label.bounds.height)")
    #expect(label.intrinsicContentSize.height <= cell.bounds.height + 0.5, "\(title)'s label taller than its cell")
    let inCell = label.convert(label.bounds, to: cell)
    #expect(cell.bounds.insetBy(dx: -0.5, dy: -0.5).contains(inCell), "\(title)'s label \(inCell) out of its cell")
  }

  extension OnScreen {
    /// The list at the caret for VoiceOver and at the text sizes (§19.5, Rulings 5, 6 and 15, Correction 15).
    @MainActor
    @Suite struct CaretListAccessTests {
      private func type(_ characters: String, in line: LineTextView) {
        for character in characters { line.insertText(String(character)) }
      }

      private func panel(_ screen: Screen) throws -> CaretList {
        try #require(screen.controller.caretList)
      }

      @Test func opening_says_how_many_choices() throws {
        let screen = try Screen.editing(accessPage())
        var spoken: [String] = []
        screen.controller.announce = { spoken.append($0) }
        let typedIn = try screen.focus(Row.p.rawValue)

        typedIn.insertText("/")
        #expect(spoken == ["9 choices"])

        typedIn.insertText("h")
        #expect(try panel(screen).rows.count == 5, "the list filtered")
        #expect(spoken == ["9 choices"], "the count is spoken once, at open")
      }

      @Test func a_keystroke_with_no_list_says_nothing() throws {
        let screen = try Screen.editing(accessPage())
        var spoken: [String] = []
        screen.controller.announce = { spoken.append($0) }
        let typedIn = try screen.focus(Row.w.rawValue)
        type(" ok", in: typedIn)
        #expect(spoken.isEmpty)
        #expect(screen.controller.caretList == nil)
      }

      @Test func the_line_keeps_voiceover_s_focus() throws {
        let screen = try Screen.editing(accessPage())
        var posted: [(UIAccessibility.Notification, Any?)] = []
        screen.controller.postsAccessibilityNotification = { posted.append(($0, $1)) }
        let typedIn = try screen.focus(Row.p.rawValue)

        typedIn.insertText("/")
        let shown = try panel(screen)
        try screen.press(typedIn, UIKeyCommand.inputDownArrow)
        typedIn.insertText("h")
        _ = screen.list

        let moved = posted.filter { notification, argument in
          guard notification == .screenChanged || notification == .layoutChanged else { return false }
          guard let view = argument as? UIView else { return argument == nil && notification == .screenChanged }
          return view === shown || view.isDescendant(of: shown)
        }
        #expect(moved.isEmpty, "posted with the list: \(moved.map(\.0))")
        #expect(typedIn.isFirstResponder)
      }

      @Test func each_row_reads_its_title_and_a_refused_one_is_not_enabled() throws {
        let screen = try Screen.editing(accessPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("/")
        let shown = try panel(screen)
        let spokenTitles = try shown.rows.indices.map { try rowCell(shown, $0).accessibilityLabel }
        #expect(spokenTitles == slashTitles)
        for index in shown.rows.indices {
          let traits = try rowCell(shown, index).accessibilityTraits
          #expect(traits.contains(.button), "\(slashTitles[index])")
          #expect(!traits.contains(.notEnabled), "\(slashTitles[index])")
        }

        try screen.press(typedIn, UIKeyCommand.inputEscape)
        let nested = try screen.focus(Row.n.rawValue)
        nested.insertText("/")
        let refused = try panel(screen)
        #expect(refused.rows.map(\.title) == slashTitles)
        for index in refused.rows.indices {
          let title = slashTitles[index]
          let traits = try rowCell(refused, index).accessibilityTraits
          #expect(try rowCell(refused, index).accessibilityLabel == title)
          if title.hasPrefix("Heading") {
            #expect(traits.contains(.notEnabled), "\(title) refused in a nested line")
          } else {
            #expect(traits.contains(.button), "\(title)")
            #expect(!traits.contains(.notEnabled), "\(title)")
          }
        }
      }

      @Test func the_highlighted_row_is_selected() throws {
        let screen = try Screen.editing(accessPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("/")
        let shown = try panel(screen)
        #expect(try rowCell(shown, 0).accessibilityTraits.contains(.selected), "Task highlighted")
        #expect(try !rowCell(shown, 1).accessibilityTraits.contains(.selected))

        try screen.press(typedIn, UIKeyCommand.inputDownArrow)

        #expect(try rowCell(shown, 1).accessibilityTraits.contains(.selected), "Bullet List highlighted")
        #expect(try !rowCell(shown, 0).accessibilityTraits.contains(.selected), "Task still selected")
      }

      @Test func at_the_accessibility_sizes_the_panel_holds_two_and_a_half_rows() throws {
        let screen = try Screen.editing(accessPage(), category: .accessibilityExtraExtraExtraLarge)
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("/")
        let shown = try panel(screen)
        _ = screen.list
        // Task 4 Step 1: 52 at `.large`.
        #expect(shown.rowHeight > 52 + 0.5, "a row is \(shown.rowHeight)")
        #expect(abs(shown.frame.width - 350) <= 0.5, "min(360, 390 - 40): \(shown.frame.width)")

        let rowsHeight = try drawnRowsHeight(shown)
        let expected = try webPlacement(screen, shown, typedIn, rowsHeight: rowsHeight)
        #expect(near(shownFrame(screen, shown), expected), "\(shownFrame(screen, shown)) is not \(expected)")
        // The room on the side it was placed, in the visible bounds' coordinates.
        let page = screen.list
        let offsetY = page.contentOffset.y
        let visible = shownFrame(screen, shown)
        let lineMid = typedIn.convert(typedIn.bounds, to: page).midY - offsetY
        let bottom = min(page.bounds.height, page.keyboardLayoutGuide.layoutFrame.minY - offsetY)
        let room =
          visible.minY >= lineMid
          ? bottom - 10 - visible.minY : visible.maxY - (page.adjustedContentInset.top + 10)
        #expect(shown.frame.height >= min(2.5 * shown.rowHeight, room) - 0.5, "\(shown.frame.height)")

        for index in shown.rows.indices { try expectNoTitleCut(shown, index) }
        // The last row is reached by scrolling the list, wholly inside the panel.
        let last = try rowCell(shown, shown.rows.count - 1)
        let rowList = shown.list
        rowList.setContentOffset(
          CGPoint(x: 0, y: max(0, rowList.contentSize.height - rowList.bounds.height)), animated: false)
        rowList.layoutIfNeeded()
        let lastInPanel = last.convert(last.bounds, to: shown)
        #expect(
          shown.bounds.insetBy(dx: -0.5, dy: -0.5).contains(lastInPanel),
          "Separator \(lastInPanel) out of the panel \(shown.bounds)")
      }

      @Test func at_the_largest_size_a_title_that_wraps_makes_the_panel_taller() throws {
        let screen = try Screen.editing(accessPage(), category: .accessibilityExtraExtraExtraLarge)
        let typedIn = try screen.focus(Row.p.rawValue)
        type("/num", in: typedIn)
        let shown = try panel(screen)
        #expect(shown.rows.map(\.title) == ["Numbered List"])
        _ = screen.list
        let wrapped = try rowCell(shown, 0)
        // Measured: two lines, 155.33 tall, where a row of one line is 93.33.
        #expect(wrapped.frame.height > shown.rowHeight + 0.5, "the row \(wrapped.frame.height)")
        #expect(
          shown.frame.height >= wrapped.frame.height - 0.5,
          "the panel \(shown.frame.height) cuts its one row \(wrapped.frame.height)")
        try expectNoTitleCut(shown, 0)
      }

      @Test func at_the_accessibility_sizes_a_wide_window_s_panel_is_360_wide() throws {
        let screen = try Screen.editing(
          accessPage(), width: 1024, height: 768, category: .accessibilityExtraExtraExtraLarge)
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("/")
        _ = screen.list
        #expect(abs(try panel(screen).frame.width - 360) <= 0.5)
      }

      @Test func the_announced_words_for_one_and_for_nine() {
        #expect(DocumentViewController.choices(1) == "1 choice")
        #expect(DocumentViewController.choices(9) == "9 choices")
      }

      // MARK: the rows as the line's custom actions (R18)

      private func actionNames(_ line: LineTextView) -> [String] {
        line.accessibilityCustomActions?.map(\.name) ?? []
      }

      private func action(_ line: LineTextView, _ name: String) throws -> UIAccessibilityCustomAction {
        try #require(line.accessibilityCustomActions?.first { $0.name == name }, "no action \(name)")
      }

      @Test func while_open_the_line_offers_its_pickable_rows_first() throws {
        let screen = try Screen.editing(accessPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("/")
        #expect(actionNames(typedIn) == slashTitles)

        try screen.press(typedIn, UIKeyCommand.inputEscape)
        let nested = try screen.focus(Row.n.rawValue)
        nested.insertText("/")
        #expect(actionNames(nested) == slashTitles.filter { !$0.hasPrefix("Heading") }, "a refused row has none")
      }

      @Test func after_a_query_only_the_listed_rows() throws {
        let screen = try Screen.editing(accessPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        type("/he", in: typedIn)
        #expect(actionNames(typedIn) == ["Heading 2", "Heading 1", "Heading 3"])
        // Offered while he composes too: the pick commits first (Ruling 10).
        typedIn.setMarkedText("a", selectedRange: NSRange(location: 1, length: 0))
        #expect(actionNames(typedIn) == ["Heading 2", "Heading 1", "Heading 3"])
      }

      @Test func closed_hidden_or_in_another_row_the_line_offers_none_of_the_list_s() throws {
        let screen = try Screen.editing(accessPage())
        let call = try screen.focus(Row.w.rawValue)
        #expect(actionNames(call).allSatisfy { !slashTitles.contains($0) }, "closed")
        type("/xyz", in: call)
        #expect(screen.controller.slash != nil && screen.controller.caretList?.isHidden == true)
        #expect(actionNames(call).allSatisfy { !slashTitles.contains($0) }, "hidden")

        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("/")
        #expect(actionNames(typedIn) == slashTitles)
        #expect(try actionNames(screen.line(Row.w.rawValue)).allSatisfy { !slashTitles.contains($0) }, "another row")
      }

      @Test func performing_a_row_s_action_picks_it() throws {
        let screen = try Screen.editing(accessPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        type("/h", in: typedIn)
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        let heading2 = try action(typedIn, "Heading 2")

        #expect(heading2.actionHandler?(heading2) == true)

        let first = try screen.blocks()[0]
        #expect(first.type == "heading")
        #expect(first.props["level"]?.intValue == 2)
        #expect(InlineContent(first.content).plain == "", "the query removed")
        #expect(screen.controller.slash == nil)
        #expect(reports == 1)
      }

      @Test func an_action_whose_row_is_gone_does_nothing() throws {
        let screen = try Screen.editing(accessPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("/")
        let task = try action(typedIn, "Task")
        typedIn.insertText("h")
        #expect(screen.controller.caretList?.rows.map(\.title).contains("Task") == false)
        let before = screen.controller.document
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }

        #expect(task.actionHandler?(task) == false)

        #expect(screen.controller.document == before)
        #expect(reports == 0)
        #expect(screen.controller.slash != nil)
        #expect(typedIn.text == "/h")
      }

      @Test func a_chip_s_day_still_follows_the_rows() throws {
        let chipped = Block(
          id: "a", type: "paragraph",
          content: .array([
            .object([
              "type": .string("dateMention"),
              "props": .object(["eventId": .string("e-1"), "date": .string("2026-11-27"), "time": .string("15:00")]),
            ]),
            run(" Call Sam"),
          ]))
        let screen = try Screen.editing([chipped], today: "2026-11-26")
        let line = try screen.focus(0)
        #expect(actionNames(line) == ["Fri, Nov 27"])
        line.insertText("/")
        let listed = try panel(screen).rows.filter(\.pickable).map(\.title)
        #expect(!listed.isEmpty)
        #expect(actionNames(line) == listed + ["Fri, Nov 27"])
      }

      @Test func a_text_size_change_while_open_places_it_again() throws {
        let screen = try Screen.editing(accessPage())
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("/")
        let shown = try panel(screen)
        _ = screen.list
        let before = shown.rowHeight

        screen.window.traitOverrides.preferredContentSizeCategory = .extraExtraLarge

        #expect(screen.wait { shown.rowHeight > before + 0.5 }, "a row is still \(shown.rowHeight)")
        var expected = CGRect.null
        let placed = screen.wait {
          guard let rowsHeight = try? drawnRowsHeight(shown),
            let wanted = try? webPlacement(screen, shown, typedIn, rowsHeight: rowsHeight)
          else { return false }
          expected = wanted
          return near(shownFrame(screen, shown), wanted)
        }
        #expect(placed, "\(shownFrame(screen, shown)) is not \(expected)")
        #expect(!shown.isHidden)
        #expect(typedIn.isFirstResponder)
      }
    }
  }
#endif
