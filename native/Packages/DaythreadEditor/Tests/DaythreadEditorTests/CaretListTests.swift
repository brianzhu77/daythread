#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// The `/` list's titles, in the web's order.
  private let slashTitles = SlashList.all.map(\.title)

  private func slashRows(refused: Set<Int> = []) -> [CaretList.Row] {
    slashTitles.enumerated().map { index, title in
      CaretList.Row(title: title, secondary: nil, pickable: !refused.contains(index))
    }
  }

  /// `a` `Walk`, `b` `/`, then `more` lines of their own.
  private func slashPage(more: Int = 0) -> [Block] {
    [block("a", "paragraph", text: "Walk"), block("b", "paragraph", text: "/")]
      + (0..<more).map { block("l\($0)", "paragraph", text: "Line \($0)") }
  }

  /// Every rect of `range` in `slashLine`, as one, in the page list's content coordinates.
  @MainActor
  private func anchorRect(_ slashLine: LineTextView, _ range: NSRange, in page: UICollectionView) throws -> CGRect {
    let start = try #require(slashLine.position(from: slashLine.beginningOfDocument, offset: range.location))
    let end = try #require(slashLine.position(from: start, offset: range.length))
    let span = try #require(slashLine.textRange(from: start, to: end))
    let union = slashLine.selectionRects(for: span).map(\.rect).filter { !$0.isNull }.reduce(CGRect.null) {
      $0.union($1)
    }
    return slashLine.convert(union, to: page)
  }

  /// Where the web's rule puts the panel, from the inputs read off the screen, in the visible bounds' coordinates.
  @MainActor
  private func webPlacement(_ screen: Screen, _ panel: CaretList, _ slashLine: LineTextView, _ range: NSRange) throws
    -> CGRect
  {
    let page = screen.list
    let offset = page.contentOffset
    let top = page.adjustedContentInset.top
    let bounds = CGRect(x: 0, y: top, width: page.bounds.width, height: page.bounds.height - top)
    let anchor = try anchorRect(slashLine, range, in: page).offsetBy(dx: -offset.x, dy: -offset.y)
    return CaretListPlacement.frame(
      rows: panel.rows.count, rowHeight: panel.rowHeight,
      accessibilitySizes: page.traitCollection.preferredContentSizeCategory.isAccessibilityCategory, anchor: anchor,
      bounds: bounds, keyboardTop: page.keyboardLayoutGuide.layoutFrame.minY - offset.y, rightToLeft: false)
  }

  /// The panel's frame in the visible bounds' coordinates.
  @MainActor
  private func shownFrame(_ screen: Screen, _ panel: CaretList) -> CGRect {
    let offset = screen.list.contentOffset
    return panel.frame.offsetBy(dx: -offset.x, dy: -offset.y)
  }

  /// A press the list is asked to lift from, as the system asks at a long press.
  private final class PanelPress: NSObject, UIDragSession {
    var items: [UIDragItem] = []
    var localContext: Any?
    var allowsMoveOperation = true
    var isRestrictedToDraggingApplication = true
    let finger: CGPoint
    init(at finger: CGPoint) { self.finger = finger }
    func location(in view: UIView) -> CGPoint { finger }
    func hasItemsConforming(toTypeIdentifiers typeIdentifiers: [String]) -> Bool { false }
    func canLoadObjects(ofClass aClass: any NSItemProviderReading.Type) -> Bool { false }
  }

  private func near(_ one: CGRect, _ other: CGRect) -> Bool {
    abs(one.minX - other.minX) <= 0.5 && abs(one.minY - other.minY) <= 0.5 && abs(one.width - other.width) <= 0.5
      && abs(one.height - other.height) <= 0.5
  }

  extension OnScreen {
    /// The list at the caret, shown by hand (nothing opens it yet): its host in the page's list, its place by the
    /// web's rule, its rows.
    @MainActor
    @Suite struct CaretListTests {
      private let slashRange = NSRange(location: 0, length: 1)

      /// The list shown at the `/` of row `item` (`b`), its caret after the `/`.
      @discardableResult
      private func showSlash(
        _ screen: Screen, rows shownRows: [CaretList.Row] = slashRows(), item: Int = 1, range: NSRange? = nil,
        onPick: @escaping (Int) -> Void = { _ in }
      ) throws -> CaretList {
        let slashLine = try screen.line(item)
        screen.controller.showCaretList(shownRows, anchor: range ?? slashRange, in: slashLine, onPick: onPick)
        _ = screen.list
        return try #require(screen.controller.caretList)
      }

      @Test func the_list_is_made_at_its_first_show_and_never_takes_the_keyboard() throws {
        let screen = try Screen.editing(slashPage())
        let slashLine = try screen.focus(1, at: 1)
        #expect(screen.controller.caretList == nil)
        let panel = try showSlash(screen)
        #expect(panel.superview === screen.list)
        #expect(slashLine.isFirstResponder, "the line keeps the keyboard")
        #expect(!panel.isFirstResponder && !panel.list.isFirstResponder)
        #expect(!panel.isHidden)
      }

      @Test func the_panel_is_placed_by_the_web_s_rule() throws {
        let screen = try Screen.editing(slashPage())
        let slashLine = try screen.focus(1, at: 1)
        let panel = try showSlash(screen)
        let expected = try webPlacement(screen, panel, slashLine, slashRange)
        #expect(near(shownFrame(screen, panel), expected), "\(shownFrame(screen, panel)) is not \(expected)")
        #expect(abs(panel.frame.width - 280) <= 0.5)
        // Step 1's measure: a system list cell is 52 points at the default size (Correction 9, ruled R10).
        #expect(abs(panel.rowHeight - 52) <= 0.5, "a row is \(panel.rowHeight)")
      }

      @Test func the_panel_never_covers_the_slash_s_line_or_the_keyboard() throws {
        // `b` is row 20 of 40.
        let blocks =
          (0..<19).map { block("t\($0)", "paragraph", text: "Top \($0)") } + [block("b", "paragraph", text: "/")]
          + (0..<20).map { block("l\($0)", "paragraph", text: "Line \($0)") }
        let screen = try Screen.editing(blocks)
        let page = screen.list
        let rowPath = IndexPath(item: 19, section: 0)
        let rowTop = try #require(page.layoutAttributesForItem(at: rowPath)).frame.minY
        page.setContentOffset(CGPoint(x: 0, y: rowTop - page.adjustedContentInset.top), animated: false)
        let slashLine = try screen.focus(19, at: 1)
        let panel = try showSlash(screen, item: 19)
        for place in ["top", "middle", "bottom"] {
          let slashRow = try #require(page.layoutAttributesForItem(at: rowPath)).frame
          let top = page.adjustedContentInset.top
          let visibleBottom = min(page.bounds.height, page.keyboardLayoutGuide.layoutFrame.minY - page.contentOffset.y)
          let offset =
            switch place {
            case "top": slashRow.minY - top
            case "middle": slashRow.midY - (top + visibleBottom) / 2
            default: slashRow.maxY - visibleBottom
            }
          page.setContentOffset(CGPoint(x: 0, y: offset), animated: false)
          _ = screen.list
          let anchor = try anchorRect(slashLine, slashRange, in: page)
          let below = panel.frame.minY >= anchor.maxY + 10 - 0.5
          let above = panel.frame.maxY <= anchor.minY - 10 + 0.5
          #expect(below || above, "at the \(place): the panel \(panel.frame) covers the slash's line \(anchor)")
          #expect(
            panel.frame.maxY <= page.keyboardLayoutGuide.layoutFrame.minY - 10 + 0.5,
            "at the \(place): the panel \(panel.frame) runs under the keyboard's top less 10")
          #expect(panel.frame.height > 0, "at the \(place)")
        }
      }

      @Test func the_list_stays_in_front_of_the_rows() throws {
        let screen = try Screen.editing(slashPage())
        try screen.focus(1, at: 1)
        let panel = try showSlash(screen)
        let walk = try screen.focus(0)
        for _ in 0..<3 { walk.insertText("\n") }
        _ = screen.list
        #expect(screen.list.subviews.last === panel)
      }

      @Test func it_moves_with_its_line_as_the_page_scrolls() throws {
        let screen = try Screen.editing(slashPage(more: 38))
        let slashLine = try screen.focus(1, at: 1)
        let panel = try showSlash(screen)
        let page = screen.list
        let placements = screen.controller.caretListPlacements
        page.setContentOffset(CGPoint(x: 0, y: page.contentOffset.y + 40), animated: false)
        #expect(screen.controller.caretListPlacements == placements + 1, "the scroll's own placement")
        _ = screen.list
        #expect(
          screen.controller.caretListPlacements == placements + 1,
          "one placement a scroll frame, its layout included: \(screen.controller.caretListPlacements - placements)")
        let expected = try webPlacement(screen, panel, slashLine, slashRange)
        #expect(near(shownFrame(screen, panel), expected), "\(shownFrame(screen, panel)) is not \(expected)")
        #expect(!panel.isHidden)
        page.delegate?.scrollViewWillBeginDragging?(page)
        #expect(!panel.isHidden, "his drag closes nothing")
        #expect(screen.controller.caretList === panel)
      }

      @Test func it_stays_at_the_slash_as_the_query_grows() throws {
        let screen = try Screen.editing(slashPage())
        let slashLine = try screen.focus(1, at: 1)
        let panel = try showSlash(screen)
        let before = panel.frame.minX
        slashLine.insertText("head")
        try showSlash(screen, range: NSRange(location: 0, length: 5))
        #expect(abs(panel.frame.minX - before) <= 0.5, "from \(before) to \(panel.frame.minX)")
      }

      @Test func a_wide_window_takes_the_desktop_figures_and_a_narrower_one_the_phone_s() throws {
        let screen = try Screen.editing(slashPage(), width: 1024, height: 768)
        let slashLine = try screen.focus(1, at: 1)
        let panel = try showSlash(screen)
        let page = screen.list
        let offset = page.contentOffset
        let anchor = try anchorRect(slashLine, slashRange, in: page).offsetBy(dx: 0, dy: -offset.y)
        let room = min(page.bounds.height, page.keyboardLayoutGuide.layoutFrame.minY - offset.y) - 10 - (anchor.maxY + 10)
        let wanted = min(9 * panel.rowHeight, 420, room)
        #expect(abs(panel.frame.height - wanted) <= 0.5, "\(panel.frame.height) is not \(wanted)")
        #expect(abs(panel.frame.width - 280) <= 0.5)

        let placements = screen.controller.caretListPlacements
        screen.window.frame = CGRect(x: 0, y: 0, width: 390, height: 768)
        _ = screen.list
        #expect(screen.controller.caretListPlacements > placements, "placed again after the layout")
        let expected = try webPlacement(screen, panel, slashLine, slashRange)
        #expect(near(shownFrame(screen, panel), expected), "\(shownFrame(screen, panel)) is not \(expected)")
        let visibleHeight = page.bounds.height - page.adjustedContentInset.top
        #expect(panel.frame.height <= min(380, visibleHeight / 2) + 0.5, "the phone's cap")
      }

      @Test func nothing_moves_the_page_s_inset() throws {
        let screen = try Screen.editing(slashPage(more: 38))
        try screen.focus(1, at: 1)
        let before = screen.list.contentInset.bottom
        let offset = screen.list.contentOffset
        try showSlash(screen)
        #expect(screen.list.contentInset.bottom == before)
        #expect(screen.list.contentOffset == offset)
        screen.controller.hideCaretList()
        _ = screen.list
        #expect(screen.list.contentInset.bottom == before)
        #expect(screen.list.contentOffset == offset)
      }

      @Test func hiding_hides_it() throws {
        let screen = try Screen.editing(slashPage(more: 38))
        try screen.focus(1, at: 1)
        let panel = try showSlash(screen)
        screen.controller.hideCaretList()
        #expect(panel.isHidden)
        let placements = screen.controller.caretListPlacements
        let page = screen.list
        page.setContentOffset(CGPoint(x: 0, y: page.contentOffset.y + 40), animated: false)
        _ = screen.list
        #expect(screen.controller.caretListPlacements == placements)
      }

      @Test func a_scroll_with_no_list_places_nothing() throws {
        let screen = try Screen.editing(slashPage(more: 38))
        let page = screen.list
        page.setContentOffset(CGPoint(x: 0, y: page.contentOffset.y + 40), animated: false)
        _ = screen.list
        #expect(screen.controller.caretList == nil)
        #expect(screen.controller.caretListPlacements == 0)
      }

      @Test func a_tap_on_the_panel_is_no_tap_under_the_last_line() throws {
        // A short page: the panel lies in the empty space under its last line.
        let screen = try Screen.editing(slashPage())
        let slashLine = try screen.focus(1, at: 1)
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        let panel = try showSlash(screen)
        let onPanel = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
        let lastRow = try screen.cell(1).frame
        #expect(onPanel.y > lastRow.maxY, "the panel lies under the last line")
        #expect(!screen.controller.takesTapUnderTheLastLine(at: onPanel))
        let words = try screen.words()
        screen.controller.tapUnderTheLastLine(at: onPanel)
        _ = screen.list
        #expect(try screen.words() == words)
        #expect(reports == 0)
        #expect(slashLine.isFirstResponder && slashLine.selectedRange == NSRange(location: 1, length: 0))

        screen.controller.hideCaretList()
        #expect(screen.controller.takesTapUnderTheLastLine(at: onPanel), "hidden, the space is the page's again")
      }

      @Test func a_press_on_the_panel_lifts_no_row_under_it() throws {
        let screen = try Screen.editing(slashPage(more: 3))
        screen.controller.dragsLines = true
        try screen.focus(1, at: 1)
        let panel = try showSlash(screen)
        let under = IndexPath(item: 2, section: 0)
        let rowCell = try screen.cell(under.item)
        let finger = CGPoint(x: min(rowCell.frame.midX, panel.frame.midX), y: rowCell.frame.midY)
        #expect(panel.frame.contains(finger), "row 2 lies under the panel")
        let press = PanelPress(at: finger)
        #expect(screen.controller.lineDrag.collectionView(screen.list, itemsForBeginning: press, at: under).isEmpty)

        screen.controller.hideCaretList()
        #expect(screen.controller.lineDrag.collectionView(screen.list, itemsForBeginning: press, at: under).count == 1)
      }

      /// The rows are clipped to the panel's rounded shape by a view inside it, while the panel itself stays unclipped
      /// so its shadow draws: a row cut by the panel's bottom draws nothing past it.
      @Test func the_rows_are_clipped_to_the_rounded_panel_and_its_shadow_is_not() throws {
        let screen = try Screen.editing(slashPage())
        try screen.focus(1, at: 1)
        let panel = try showSlash(screen)
        panel.layoutIfNeeded()
        panel.list.layoutIfNeeded()
        let holders = sequence(first: panel.list as UIView, next: \.superview).dropFirst().prefix { $0 !== panel }
        let clipping = try #require(
          holders.first { $0.clipsToBounds && $0.layer.cornerRadius > 0 }, "a view holding the list clips it, rounded")
        #expect(clipping.layer.masksToBounds)
        #expect(clipping.layer.cornerRadius == 13)
        #expect(clipping.layer.cornerCurve == .continuous)
        let clipped = clipping.convert(clipping.bounds, to: panel)
        #expect(near(clipped, panel.bounds), "the clipping view \(clipped) is the panel \(panel.bounds)")
        #expect(!panel.clipsToBounds && !panel.layer.masksToBounds, "the panel itself is not clipped")
        #expect(panel.layer.shadowOpacity > 0 && panel.layer.shadowPath != nil, "the panel draws the shadow")

        // The nine rows are taller than the panel: a row lies across its bottom.
        let bottom = clipping.bounds.maxY
        let cut = try #require(
          panel.list.visibleCells.first { cell in
            let frame = cell.convert(cell.bounds, to: clipping)
            return frame.minY < bottom && frame.maxY > bottom
          }, "a row across the panel's bottom \(bottom)")
        // What of it draws: its frame cut by every view between it and the clipping view that clips.
        var drawn = cut.convert(cut.bounds, to: clipping)
        for holder in sequence(first: cut.superview, next: { $0?.superview }).prefix(while: { $0 !== clipping }) {
          guard let holder, holder.clipsToBounds else { continue }
          drawn = drawn.intersection(holder.convert(holder.bounds, to: clipping))
        }
        if clipping.clipsToBounds { drawn = drawn.intersection(clipping.bounds) }
        #expect(
          clipping.bounds.insetBy(dx: -0.5, dy: -0.5).contains(drawn),
          "the cut row draws \(drawn), past the clipping view \(clipping.bounds)")
      }

      /// R22: the indicators flashed once when the list opens with rows it does not show (nine rows of 52 in a panel
      /// held to 380), never at a filter keystroke, never when every row shows, nothing while the list is closed.
      @Test func the_indicators_flash_once_at_an_open_with_rows_hidden() throws {
        let screen = try Screen.editing([block("a", "paragraph", text: "Walk"), block("b", "paragraph", text: nil)])
        let typedIn = try screen.focus(1)
        typedIn.insertText("a")
        _ = screen.list
        #expect(screen.controller.caretList == nil, "a keystroke with the list closed makes nothing")
        typedIn.insertText("/")
        _ = screen.list
        let panel = try #require(screen.controller.caretList)
        #expect(panel.rowsHeight(width: panel.bounds.width) > panel.bounds.height + 0.5, "rows hidden")
        #expect(panel.indicatorFlashes == 1)
        typedIn.insertText("h")
        _ = screen.list
        #expect(panel.rows.count == 5)
        #expect(panel.indicatorFlashes == 1, "a filter keystroke flashes nothing")
        screen.controller.showCaretList(
          panel.rows, anchor: NSRange(location: 1, length: 2), in: typedIn, keepingHighlight: true, onPick: { _ in })
        _ = screen.list
        #expect(panel.indicatorFlashes == 1, "a redraw flashes nothing")
      }

      @Test func an_open_with_every_row_shown_flashes_nothing() throws {
        let screen = try Screen.editing(slashPage(), height: 1200)
        let slashLine = try screen.focus(1, at: 1)
        let twoRows = Array(slashRows().prefix(2))
        screen.controller.showCaretList(twoRows, anchor: slashRange, in: slashLine, opening: true, onPick: { _ in })
        _ = screen.list
        let panel = try #require(screen.controller.caretList)
        #expect(abs(panel.rowsHeight(width: panel.bounds.width) - panel.bounds.height) <= 0.5, "every row shown")
        #expect(panel.indicatorFlashes == 0)
      }

      @Test func the_highlight_starts_on_the_first_row_it_can_and_wraps() throws {
        let screen = try Screen.editing(slashPage())
        try screen.focus(1, at: 1)
        let threeRows = [
          CaretList.Row(title: "A", secondary: nil, pickable: false),
          CaretList.Row(title: "B", secondary: nil, pickable: true),
          CaretList.Row(title: "C", secondary: nil, pickable: true),
        ]
        let panel = try showSlash(screen, rows: threeRows)
        #expect(panel.highlighted == 1)
        panel.move(.down)
        #expect(panel.highlighted == 2)
        panel.move(.down)
        #expect(panel.highlighted == 1, "wraps past the end, over the refused row")
        panel.move(.up)
        #expect(panel.highlighted == 2, "wraps past the start, over the refused row")
        #expect(panel.list.indexPathsForSelectedItems == [IndexPath(item: 2, section: 0)], "drawn selected")
      }

      @Test func the_same_rows_apply_nothing() throws {
        let screen = try Screen.editing(slashPage())
        try screen.focus(1, at: 1)
        let panel = try showSlash(screen)
        let applies = panel.applies
        try showSlash(screen)
        #expect(panel.applies == applies)
        try showSlash(screen, rows: Array(slashRows().prefix(3)))
        #expect(panel.applies == applies + 1)
      }

      @Test func a_tap_hands_the_row_s_index_and_a_refused_row_takes_none() throws {
        let screen = try Screen.editing(slashPage())
        try screen.focus(1, at: 1)
        var picked: [Int] = []
        let panel = try showSlash(screen, rows: slashRows(refused: [2]), onPick: { picked.append($0) })
        let rowList = panel.list
        let second = IndexPath(item: 1, section: 0)
        #expect(rowList.delegate?.collectionView?(rowList, shouldSelectItemAt: second) == true)
        rowList.delegate?.collectionView?(rowList, didSelectItemAt: second)
        #expect(picked == [1])
        #expect(rowList.delegate?.collectionView?(rowList, shouldSelectItemAt: IndexPath(item: 2, section: 0)) == false)
      }

      @Test func a_refused_row_is_drawn_disabled() throws {
        let screen = try Screen.editing(slashPage())
        try screen.focus(1, at: 1)
        let panel = try showSlash(screen, rows: slashRows(refused: [2]))
        panel.list.layoutIfNeeded()
        let refusedCell = try #require(panel.list.cellForItem(at: IndexPath(item: 2, section: 0)))
        var state = refusedCell.configurationState
        state.isDisabled = true
        var system = UIListContentConfiguration.cell()
        system.text = "Heading 2"
        let drawn = try #require(refusedCell.contentConfiguration as? UIListContentConfiguration)
        #expect(drawn == system.updated(for: state))
      }
    }
  }
#endif
