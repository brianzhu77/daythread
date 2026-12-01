#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// The day the to-do rows are drawn on, when a test needs their facts.
  private let today = "2026-11-26"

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

  /// A to-do row planned for `today`.
  private func todoRow(_ id: String, _ taskId: String, _ words: String, children: [Block] = []) -> Block {
    var props = JSONObject()
    props["taskId"] = .string(taskId)
    props["role"] = .string("plan")
    props["planDate"] = .string(today)
    return Block(
      id: id, type: "task", props: props, content: words.isEmpty ? .array([]) : .array([run(words)]),
      children: children)
  }

  private func heading(_ id: String, _ words: String) -> Block {
    block(id, "heading", ["level": .number("1")], text: words)
  }

  /// The page of `GuestRowTests`: a heading `TODO`, a to-do `t1` with `n1` nested under it, an empty to-do `t2`, a
  /// bullet `b1`, a heading `Notes`, and the lines `p1`…`p<lines>`.
  private func dayBlocks(lines: Int = 40) -> [Block] {
    [
      heading("h1", "TODO"),
      todoRow("t1", "k1", "Call the bank", children: [block("n1", "paragraph", text: "Ask about the card")]),
      todoRow("t2", "k2", ""),
      block("b1", "bulletListItem", text: "A bullet of his"),
      heading("h2", "Notes"),
    ] + paragraphs(lines)
  }

  private func paragraphs(_ count: Int) -> [Block] {
    (1...count).map { block("p\($0)", "paragraph", text: "Line \($0)") }
  }

  private let dayTasks = [openTodo("k1"), openTodo("k2")]

  /// The host's `Another day`: two days and `Pick date…`, each id carrying the day the menu was made for.
  private let anotherDay = GuestRow.Menu(
    title: "Another day", label: "Another day", menuTitle: "Move to",
    items: [
      GuestRow.Menu.Item(id: "day:2026-11-28@2026-11-26", title: "Sat 11/28", spokenName: "Move to Sat, Nov 28"),
      GuestRow.Menu.Item(id: "day:2026-11-30@2026-11-26", title: "Mon 11/30", spokenName: "Move to Mon, Nov 30"),
      GuestRow.Menu.Item(id: "pick@2026-11-26", title: "Pick date\u{2026}", spokenName: "Move to another day"),
    ])

  /// The same menu made a day later (the host's today moved on): other days, other ids.
  private let fridaysAnotherDay = GuestRow.Menu(
    title: "Another day", label: "Another day", menuTitle: "Move to",
    items: [
      GuestRow.Menu.Item(id: "day:2026-11-30@2026-11-27", title: "Mon 11/30", spokenName: "Move to Mon, Nov 30"),
      GuestRow.Menu.Item(id: "pick@2026-11-27", title: "Pick date\u{2026}", spokenName: "Move to another day"),
    ])

  /// A carried to-do skipped on two days, with the two actions a suggestion has and, by default, `Another day`.
  private func guest(
    _ id: String, after lineID: String? = "t2", words: String = "Water the ferns", detail: String = "skipped Sun, Mon",
    spokenDetail: String? = "skipped Sun 11/22, Mon 11/23", menu: GuestRow.Menu? = anotherDay
  ) -> GuestRow {
    GuestRow(
      id: id, place: .after(lineID: lineID), kind: .todo, words: words, detail: detail, spokenDetail: spokenDetail,
      spokenKind: "Suggestion",
      actions: [
        GuestRow.Action(id: "apply", symbol: "checkmark", label: "Apply \(words)", spokenName: "Apply"),
        GuestRow.Action(id: "skip", symbol: "xmark", label: "Skip \(words)", spokenName: "Skip"),
      ],
      menu: menu)
  }

  extension OnScreen {
    /// A menu button at the end of a guest's small text (§14.6; Review Focus 1 and 4).
    @MainActor
    @Suite struct GuestMenuTests {
      /// The list's items as names: a line's id, or `guest:` and the guest's id.
      private func listed(_ screen: Screen) -> [String] {
        _ = screen.list
        return screen.controller.orderedItems.map {
          switch $0 {
          case .line(let id): id
          case .guest(let id): "guest:\(id)"
          }
        }
      }

      private func item(_ name: String, in screen: Screen) throws -> Int {
        try #require(listed(screen).firstIndex(of: name), "\(name) is not listed")
      }

      private func guestCell(_ id: String, in screen: Screen) throws -> GuestRowCell {
        try #require(try screen.cell(try item("guest:\(id)", in: screen)) as? GuestRowCell, "guest \(id) has no cell")
      }

      /// A view's frame in the cell's coordinates.
      private func frame(_ view: UIView, in cell: UIView) -> CGRect { view.convert(view.bounds, to: cell) }

      /// The page with `s1` (detail `detail`, with the menu) after `t2` and `n1` (the same guest with no menu) after
      /// `b1`, on a screen tall enough that every row is laid out at the largest text size.
      private func showing(
        detail: String = "skipped Sun, Mon", width: CGFloat = 390, height: CGFloat = 3200,
        category: UIContentSizeCategory = .large
      ) throws -> Screen {
        let screen = try Screen.editing(
          dayBlocks(lines: 3), tasks: dayTasks, width: width, height: height, category: category)
        screen.controller.setGuestRows([
          guest("s1", detail: detail), guest("n1", after: "b1", detail: detail, menu: nil),
        ])
        _ = screen.list
        _ = screen.wait(0.3) { false }
        screen.window.layoutIfNeeded()
        return screen
      }

      /// The small text as the content configuration holds it.
      private func smallText(_ cell: GuestRowCell) -> NSAttributedString? {
        (cell.contentConfiguration as? UIListContentConfiguration)?.secondaryAttributedText
      }

      /// The small text's frame as the system lays it out, in the cell.
      private func smallTextFrame(_ cell: GuestRowCell) throws -> CGRect {
        let content = try #require(cell.contentView as? UIListContentView)
        let guide = try #require(content.secondaryTextLayoutGuide, "the row has no small text")
        return content.convert(guide.layoutFrame, to: cell)
      }

      private func footnote(_ cell: GuestRowCell) -> UIFont {
        UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: cell.traitCollection)
      }

      private func textWidth(_ text: String, _ font: UIFont) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
      }

      // MARK: where it is

      @Test func the_button_follows_the_small_text_when_both_fit() throws {
        let screen = try showing()
        let cell = try guestCell("s1", in: screen)
        let plain = try guestCell("n1", in: screen)
        let font = footnote(cell)
        let small = try smallTextFrame(cell)
        #expect(!cell.menuButton.isHidden, "the button is not shown")
        let title = cell.menuTitleRect
        #expect(
          abs(title.minY - (small.maxY - font.lineHeight)) <= 1,
          "the title \(title) is not on the small text's last line (\(small))")
        let after = textWidth("skipped Sun, Mon \u{00B7} ", font)
        #expect(title.minX >= small.minX + after - 1, "the title at \(title.minX) starts before the small text's end")
        #expect(
          abs(cell.bounds.height - plain.bounds.height) <= 0.5,
          "the row is \(cell.bounds.height) tall, without a menu \(plain.bounds.height)")
        let string = try #require(smallText(cell)).string
        #expect(string.contains("\u{00B7}\u{00A0}"), "the small text \(string.debugDescription) has no ` · ` before the button")
      }

      @Test func wrapped_under_the_small_text_no_dot_leads_its_line() throws {
        let screen = try showing(detail: "skipped 11/14, 11/15, Mon", category: .accessibilityLarge)
        let cell = try guestCell("s1", in: screen)
        let plain = try guestCell("n1", in: screen)
        let small = try smallTextFrame(cell)
        let title = cell.menuTitleRect
        #expect(abs(title.minX - small.minX) <= 0.5, "the title at \(title.minX) does not start the line (\(small.minX))")
        let string = try #require(smallText(cell)).string
        #expect(!string.contains("\u{00B7}"), "a dot in \(string.debugDescription)")
        let lineHeight = footnote(cell).lineHeight
        #expect(
          abs(cell.bounds.height - plain.bounds.height - lineHeight) <= 1,
          "the row is \(cell.bounds.height) tall, without a menu \(plain.bounds.height), a line \(lineHeight)")
      }

      @Test func at_the_largest_size_on_a_narrow_screen_the_title_wraps_and_is_never_cut() throws {
        let screen = try showing(width: 320, category: .accessibilityExtraExtraExtraLarge)
        let cell = try guestCell("s1", in: screen)
        let small = try smallTextFrame(cell)
        let title = cell.menuTitleRect
        let lineHeight = footnote(cell).lineHeight
        #expect(title.width <= small.width + 0.5, "the title is \(title.width) wide, its column \(small.width)")
        #expect(title.height >= 2 * lineHeight - 1, "the title is \(title.height) tall, a line \(lineHeight)")
        #expect(abs(title.minX - small.minX) <= 0.5, "the title at \(title.minX), the column at \(small.minX)")
        let clear = title.insetBy(dx: 0.5, dy: 0.5)
        #expect(!clear.intersects(frame(cell.wordsLabel, in: cell)), "the title \(title) is over the words")
        for symbol in ["checkmark", "xmark"] {
          let button = try #require(cell.button(symbol: symbol))
          #expect(!clear.intersects(frame(button, in: cell)), "the title \(title) is over the \(symbol)")
        }
        let string = try #require(smallText(cell)).string
        #expect(!string.contains("\u{00B7}"), "a dot in \(string.debugDescription)")
        let drawn = try titlePixels(cell, clipped: true)
        #expect(hasInk(drawn), "nothing of the title was drawn")
        #expect(drawn == (try titlePixels(cell, clipped: false)), "the title is drawn cut")
      }

      /// Whether RGBA bytes rendered over black hold any ink: something of the title was drawn, so two renders compared
      /// are not two empty rects.
      private func hasInk(_ pixels: [UInt8]) -> Bool {
        stride(from: 0, to: pixels.count, by: 4).contains { pixels[$0] > 8 || pixels[$0 + 1] > 8 || pixels[$0 + 2] > 8 }
      }

      /// The join's kind, for an argument to name.
      private func joinKind(_ join: GuestRowCell.MenuJoin) -> String {
        switch join {
        case .inline: "inline"
        case .ownLine: "ownLine"
        case .wrapped: "wrapped"
        }
      }

      /// The cell drawn (as the screen draws its layers) inside the title's rect, as RGBA bytes at scale 2; with
      /// `clipped` false the view the button clips its title with lets everything through.
      private func titlePixels(_ cell: GuestRowCell, clipped: Bool) throws -> [UInt8] {
        let container = try #require(cell.menuButton.titleLabel?.superview, "the title is in no view")
        let was = container.clipsToBounds
        container.clipsToBounds = clipped && was
        defer { container.clipsToBounds = was }
        let rect = cell.menuTitleRect.integral
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        let image = UIGraphicsImageRenderer(bounds: rect, format: format).image { context in
          UIColor.black.setFill()
          context.fill(rect)
          cell.layer.render(in: context.cgContext)
        }
        let picture = try #require(image.cgImage)
        let (width, height) = (picture.width, picture.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let bitmap = try #require(
          CGContext(
            data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        bitmap.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        return bytes
      }

      /// After the words, on a line of its own, and wrapped at the largest size on a narrow screen: the title's glyphs
      /// are drawn whole, nothing of them cut by the button's own clip.
      @Test(arguments: [
        (UIContentSizeCategory.large, CGFloat(390), "inline"),
        (UIContentSizeCategory.accessibilityExtraExtraExtraLarge, CGFloat(390), "ownLine"),
        (UIContentSizeCategory.accessibilityExtraExtraExtraLarge, CGFloat(320), "wrapped"),
      ])
      func the_title_is_drawn_whole(category: UIContentSizeCategory, width: CGFloat, joined: String) throws {
        let screen = try showing(width: width, category: category)
        let cell = try guestCell("s1", in: screen)
        #expect(joinKind(cell.menuJoin) == joined, "\(category) \(width): joined \(cell.menuJoin)")
        let drawn = try titlePixels(cell, clipped: true)
        #expect(hasInk(drawn), "\(category) \(width): nothing of the title was drawn")
        #expect(drawn == (try titlePixels(cell, clipped: false)), "\(category) \(width): the title is drawn cut")
      }

      // MARK: the join

      /// The join of `skipped Sun, Mon` with a title `titleWidth` wide (its indicator included) in a column `column`
      /// wide, at the default text size.
      private func join(column: CGFloat, titleWidth: CGFloat = 90, detail: String = "skipped Sun, Mon")
        -> GuestRowCell.MenuJoin
      {
        let traits = UITraitCollection(preferredContentSizeCategory: .large)
        let font = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: traits)
        let words = detail.isEmpty ? nil : NSAttributedString(string: detail, attributes: [.font: font])
        return GuestRowCell.decideJoin(
          after: words, title: "Another day", titleWidth: titleWidth, column: column, traits: traits)
      }

      /// Decided from the words, the column, the title and the text size alone, never from where the label drew the
      /// text last: after the words while they and the title fit the column, on its own line when not, wrapped (one
      /// place a line, the column less a point wide) when the title alone is wider.
      @Test func the_join_is_decided_by_the_column_alone() throws {
        let font = UIFont.preferredFont(
          forTextStyle: .footnote, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large))
        let needed = ceil(textWidth("skipped Sun, Mon \u{00B7}\u{00A0}", font)) + 90
        #expect(join(column: needed + 1) == .inline)
        #expect(join(column: 400) == .inline)
        #expect(join(column: needed - 2) == .ownLine)
        #expect(join(column: 91) == .ownLine, "the title fits a column of its own width")
        let narrow = join(column: 80)
        #expect(narrow == .wrapped(lines: 2, width: 79), "\(narrow)")
        let alone = join(column: 70, detail: "")
        #expect(alone == .wrapped(lines: 2, width: 69), "\(alone)")
        #expect(join(column: 200, detail: "") == .inline)
      }

      /// Once the list has settled, more layout passes lay nothing out again and change no join, in each layout.
      @Test(arguments: [
        ("skipped Sun, Mon", UIContentSizeCategory.large, CGFloat(390), "inline"),
        ("skipped 11/14, 11/15, Mon", UIContentSizeCategory.accessibilityLarge, CGFloat(390), "ownLine"),
        ("skipped Sun, Mon", UIContentSizeCategory.accessibilityExtraExtraExtraLarge, CGFloat(320), "wrapped"),
      ])
      func a_settled_row_places_its_button_once(
        detail: String, category: UIContentSizeCategory, width: CGFloat, joined: String
      ) throws {
        let screen = try showing(detail: detail, width: width, category: category)
        let cell = try guestCell("s1", in: screen)
        #expect(joinKind(cell.menuJoin) == joined, "\(detail) \(category): joined \(cell.menuJoin)")
        let copies = cell.menuTextLayouts
        let settledJoin = cell.menuJoin
        let text = smallText(cell)?.string
        for _ in 0..<5 {
          cell.setNeedsLayout()
          cell.contentView.setNeedsLayout()
          screen.list.collectionViewLayout.invalidateLayout()
          screen.window.layoutIfNeeded()
          _ = screen.wait(0.1) { false }
        }
        #expect(try guestCell("s1", in: screen) === cell)
        #expect(cell.menuTextLayouts == copies, "\(detail) \(category): \(cell.menuTextLayouts - copies) more copies")
        #expect(cell.menuJoin == settledJoin)
        #expect(smallText(cell)?.string == text)
      }

      @Test func the_copy_breaks_lines_as_the_label_does() throws {
        let screen = try showing(detail: "skipped Sat, Sun", category: .accessibilityExtraExtraExtraLarge)
        let cell = try guestCell("s1", in: screen)
        let small = try smallTextFrame(cell)
        let labelLines = Int((small.height / footnote(cell).lineHeight).rounded())
        #expect(cell.menuCopyLines >= 2, "the copy has \(cell.menuCopyLines) lines")
        #expect(cell.menuCopyLines == labelLines, "the copy has \(cell.menuCopyLines) lines, the label \(labelLines)")
        let text = try #require(smallText(cell))
        let style = try #require(
          text.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle, "no paragraph style")
        #expect(style.lineBreakStrategy == [])
        #expect(style.lineBreakMode == .byWordWrapping)
      }

      @Test(arguments: [
        (UIContentSizeCategory.large, CGFloat(390), CGFloat(3200)),
        (UIContentSizeCategory.accessibilityExtraExtraExtraLarge, CGFloat(390), CGFloat(3200)),
        (UIContentSizeCategory.large, CGFloat(844), CGFloat(390)),
      ])
      func the_target_is_44_tall_and_takes_no_touch_from_the_checkmark_or_the_xmark(
        category: UIContentSizeCategory, width: CGFloat, height: CGFloat
      ) throws {
        let screen = try showing(width: width, height: height, category: category)
        let cell = try guestCell("s1", in: screen)
        let plain = try guestCell("n1", in: screen)
        let target = cell.menuButton.frame
        #expect(
          target.height >= min(44, cell.bounds.height) - 0.01,
          "\(category) \(width): the target is \(target.height) tall in a row \(cell.bounds.height) tall")
        #expect(cell.bounds.insetBy(dx: -0.01, dy: -0.01).contains(target), "\(category) \(width): \(target) leaves its row")
        for symbol in ["checkmark", "xmark"] {
          let button = try #require(cell.button(symbol: symbol))
          let centre = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: cell)
          #expect(cell.hitTest(centre, with: nil) === button, "\(category) \(width): the \(symbol) takes no touch")
        }
        let title = cell.menuTitleRect
        #expect(
          cell.hitTest(CGPoint(x: title.midX, y: title.midY), with: nil) === cell.menuButton,
          "\(category) \(width): the title takes no touch")
        if smallText(cell)?.string.contains("\u{00B7}") == true {
          #expect(
            cell.bounds.height <= plain.bounds.height + 0.5,
            "\(category) \(width): the row is \(cell.bounds.height) tall, without a menu \(plain.bounds.height)")
        }
      }

      // MARK: what it reports

      @Test func choosing_an_item_reports_the_guest_and_the_item() throws {
        let screen = try showing()
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        let cell = try guestCell("s1", in: screen)
        let menu = try #require(cell.menuButton.menu)
        #expect(menu.title == "Move to")
        #expect(menu.children.map(\.title) == ["Sat 11/28", "Mon 11/30", "Pick date\u{2026}"])
        #expect(cell.menuButton.showsMenuAsPrimaryAction)
        #expect(cell.menuButton.configuration?.indicator == .popup)
        #expect(cell.chose("day:2026-11-28@2026-11-26", of: "s1"))
        #expect(used == ["s1:day:2026-11-28@2026-11-26"])
      }

      @Test func the_menu_is_disabled_while_held_and_an_item_then_reports_nothing() throws {
        let screen = try showing()
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        let cell = try guestCell("s1", in: screen)
        #expect(cell.menuButton.isEnabled)

        screen.controller.pausesRowActions = true
        screen.window.layoutIfNeeded()
        #expect(try guestCell("s1", in: screen) === cell, "reconfigured in place")
        #expect(!cell.menuButton.isEnabled)
        #expect(!cell.chose("day:2026-11-28@2026-11-26", of: "s1"))
        #expect(used.isEmpty)

        screen.controller.pausesRowActions = false
        screen.window.layoutIfNeeded()
        #expect(cell.menuButton.isEnabled)
        #expect(cell.chose("pick@2026-11-26", of: "s1"))
        #expect(used == ["s1:pick@2026-11-26"])
      }

      @Test func an_item_for_a_guest_no_longer_drawn_reports_nothing() throws {
        let screen = try showing()
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        let cell = try guestCell("s1", in: screen)
        screen.controller.setGuestRows([])
        _ = screen.list
        #expect(!cell.chose("day:2026-11-28@2026-11-26", of: "s1"))
        #expect(used.isEmpty)
      }

      /// An open menu closes when its menu goes: made again for a new today, or taken away; never on a configure that
      /// leaves it as it was (an open menu stays up through a redraw). A unit test cannot see a menu that is not open:
      /// this counts the closes the cell asks for (`menuCloses`); the simulator sees an open one close.
      @Test func the_menu_closes_when_it_changes_or_goes_and_only_then() throws {
        let screen = try showing()
        let cell = try guestCell("s1", in: screen)
        let closes = cell.menuCloses

        screen.controller.pausesRowActions = true
        screen.window.layoutIfNeeded()
        screen.controller.pausesRowActions = false
        screen.window.layoutIfNeeded()
        #expect(try guestCell("s1", in: screen) === cell, "reconfigured in place")
        #expect(cell.menuCloses == closes, "an unchanged menu stays open through a redraw")

        screen.controller.setGuestRows([guest("s1", menu: fridaysAnotherDay), guest("n1", after: "b1", menu: nil)])
        _ = screen.list
        screen.window.layoutIfNeeded()
        #expect(try guestCell("s1", in: screen) === cell, "reconfigured in place")
        #expect(cell.menuCloses == closes + 1, "made again for a new today")

        screen.controller.setGuestRows([guest("s1", menu: nil), guest("n1", after: "b1", menu: nil)])
        _ = screen.list
        screen.window.layoutIfNeeded()
        #expect(try guestCell("s1", in: screen) === cell, "reconfigured in place")
        #expect(cell.menuCloses == closes + 2, "its menu gone")
      }

      @Test func a_reused_cell_reports_nothing_for_an_old_guests_menu() throws {
        let screen = try showing()
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        let cell = try guestCell("s1", in: screen)
        #expect(!cell.chose("day:2026-11-28@2026-11-26", of: "old"))
        #expect(!cell.chose("apply", of: "s1"), "an action that is no item of the menu")
        #expect(used.isEmpty)
      }

      @Test func voiceover_reads_one_element_with_the_menus_items_as_actions() throws {
        let screen = try showing()
        var used: [String] = []
        screen.controller.onGuestAction = { used.append("\($0):\($1)") }
        let cell = try guestCell("s1", in: screen)
        #expect(cell.isAccessibilityElement)
        #expect(cell.accessibilityLabel == "Suggestion, Water the ferns, skipped Sun 11/22, Mon 11/23")
        let actions = cell.accessibilityCustomActions ?? []
        #expect(
          actions.map(\.name) == [
            "Apply", "Skip", "Move to Sat, Nov 28", "Move to Mon, Nov 30", "Move to another day",
          ])
        let third = try #require(actions.count > 2 ? actions[2] : nil)
        #expect(third.actionHandler?(third) == true)
        #expect(used == ["s1:day:2026-11-28@2026-11-26"])
        // The row is the one element; the button, as the checkmark is, is a button inside it, with its label for Voice
        // Control and Full Keyboard Access (and the UI tests' lookup).
        #expect(cell.accessibilityElements == nil || cell.accessibilityElements?.isEmpty == true)
        #expect(cell.menuButton.accessibilityLabel == "Another day")
        // Whatever UIKit answers for a button (without an assistive technology running, false for every one), the menu
        // button answers as the checkmark does: nothing of the cell's sets it.
        let check = try #require(cell.button(symbol: "checkmark"))
        #expect(
          cell.menuButton.isAccessibilityElement == check.isAccessibilityElement,
          "the menu button is set apart from the checkmark")
      }

      @Test func source_rect_of_a_guest_is_its_menu_title() throws {
        let screen = try showing()
        let cell = try guestCell("s1", in: screen)
        let title = cell.convert(cell.menuTitleRect, to: screen.list)
        let source = try #require(screen.controller.sourceRect(ofGuest: "s1"))
        #expect(
          abs(source.minX - title.minX) <= 0.5 && abs(source.minY - title.minY) <= 0.5
            && abs(source.width - title.width) <= 0.5 && abs(source.height - title.height) <= 0.5,
          "the source \(source), the title \(title)")
        let plain = try guestCell("n1", in: screen)
        #expect(screen.controller.sourceRect(ofGuest: "n1") == plain.frame)
        #expect(screen.controller.sourceRect(ofGuest: "gone") == nil)
      }

      // MARK: the cost

      @Test func a_keystroke_makes_no_text_layout_for_the_menu() throws {
        let screen = try Screen.editing(paragraphs(12))
        // Three after the words above the typed line, one on a line of its own above it, one below it (which a key that
        // wraps the line moves down).
        screen.controller.setGuestRows([
          guest("g1", after: "p1"), guest("g2", after: "p2"), guest("g3", after: "p3"),
          guest("g4", after: "p4", detail: "skipped Thu 11/12, Fri 11/13, Sat"), guest("g5", after: "p7"),
        ])
        let typed = try item("p6", in: screen)
        let line = try screen.focus(typed)
        #expect(line.rowID == "p6")
        func layouts() -> Int {
          screen.list.visibleCells.compactMap { $0 as? GuestRowCell }.filter { !$0.isHidden }.map(\.menuTextLayouts)
            .reduce(0, +)
        }
        _ = screen.wait(1) { false }
        let ownLine = try guestCell("g4", in: screen)
        #expect(ownLine.menuJoin == .ownLine, "g4's button is not on a line of its own: \(ownLine.menuJoin)")
        let below = try guestCell("g5", in: screen)
        #expect(!below.isHidden && below.menuTextLayouts >= 1, "the guest below the typed line is not placed")
        let settled = layouts()
        #expect(settled >= 5, "no button was placed")
        for _ in 0..<30 {
          line.insertText("x")
          screen.window.layoutIfNeeded()
        }
        #expect(layouts() == settled, "30 keys that do not wrap laid the small text out \(layouts() - settled) times")
        let words = Array("word ")
        for index in 0..<120 {
          line.insertText(String(words[index % words.count]))
          screen.window.layoutIfNeeded()
        }
        _ = screen.wait(0.3) { false }
        #expect(layouts() == settled, "120 keys that wrap laid the small text out \(layouts() - settled) times")
      }

      // MARK: without a menu

      @Test func a_guest_without_a_menu_is_unchanged() throws {
        let screen = try showing()
        let plain = try guestCell("n1", in: screen)
        let text = try #require(smallText(plain))
        #expect(text.string == "skipped Sun, Mon")
        var attachments = 0
        var styles = 0
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attributes, _, _ in
          if attributes[.attachment] != nil { attachments += 1 }
          if attributes[.paragraphStyle] != nil { styles += 1 }
        }
        #expect(attachments == 0 && styles == 0, "the small text has \(attachments) attachments, \(styles) styles")
        #expect(plain.menuButton.isHidden)
        #expect(plain.menuTextLayouts == 0)
        #expect((plain.accessibilityCustomActions ?? []).map(\.name) == ["Apply", "Skip"])
      }
    }
  }
#endif
