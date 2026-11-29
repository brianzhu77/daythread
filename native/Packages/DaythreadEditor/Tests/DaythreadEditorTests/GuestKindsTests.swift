#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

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

  private func todoRow(_ id: String, _ taskId: String, _ words: String, children: [Block] = []) -> Block {
    var props = JSONObject()
    props["taskId"] = .string(taskId)
    return Block(
      id: id, type: "task", props: props, content: .array(words.isEmpty ? [] : [run(words)]), children: children)
  }

  /// The page of `GuestTapTests`: a heading `TODO`, a to-do `t1` with `n1` nested under it, an empty to-do `t2`, a
  /// bullet `b1`, a heading `Notes`, the lines `p1`…`p40`.
  private func dayBlocks() -> [Block] {
    [
      block("h1", "heading", ["level": .number("1")], text: "TODO"),
      todoRow("t1", "k1", "Call Mom", children: [block("n1", "paragraph", text: "Ask about the card")]),
      todoRow("t2", "k2", ""),
      block("b1", "bulletListItem", text: "A bullet of his"),
      block("h2", "heading", ["level": .number("1")], text: "Notes"),
    ] + (1...40).map { block("p\($0)", "paragraph", text: "Line \($0)") }
  }

  private let dayTasks = [openTodo("k1"), openTodo("k2")]

  /// Sixty characters: wraps at every text size.
  private let longTitle = "Planning the spring trip with the whole family and the dog!!"

  /// With tabular figures every time of one half of the day is as wide as `12:00` of it, but `AM` is wider than `PM`:
  /// `10:30 AM` is wider than `12:00 PM`.
  private let widest = ["12:00 AM", "12:00 PM", "All day"]

  /// A timed guest after `b1`, as an events row is drawn: its time, the title in the primary ink, the place in the
  /// tertiary ink led by its symbol.
  private func timed(
    _ id: String, time: String, quiet: Bool = false, words: String, detail: String, tap: Bool = true,
    wordsInk: GuestRow.Ink = .primary
  ) -> GuestRow {
    GuestRow(
      id: id, place: .after(lineID: "b1"), kind: .timed(GuestRow.LeadingText(text: time, quiet: quiet, widest: widest)),
      words: words, detail: detail, spokenKind: "", actions: [], tap: tap ? GuestRow.Tap(id: "open") : nil,
      wordsInk: wordsInk, detailInk: .tertiary, detailSymbol: "arrow.turn.down.right")
  }

  /// The label row `Events`, then three timed guests after `b1`; a to-do guest `s1` after `t1` for the column.
  private func guests() -> [GuestRow] {
    [
      GuestRow(
        id: "s1", place: .after(lineID: "t1"), kind: .todo, words: "Fix the bike", detail: "Thu 11/19",
        spokenKind: "Suggestion", actions: []),
      GuestRow(
        id: "lab", place: .after(lineID: "b1"), kind: .label, words: "Events", detail: "", spokenKind: "", actions: []),
      timed("e1", time: "10:30 AM", words: "Standup with Lu", detail: "Thu, Oct 22 · Notes"),
      timed("e2", time: "All day", quiet: true, words: "Lunch with Kathy", detail: "in Notes", tap: false),
      timed("e3", time: "12:00 PM", words: longTitle, detail: "Trip notes"),
    ]
  }

  extension OnScreen {
    /// A guest row with a leading text column, a label row, the inks of a guest's words and small text, and the
    /// symbol leading its small text (Task 7 of 1d.3a).
    @MainActor
    @Suite struct GuestKindsTests {
      /// The page with `guests()`, on a screen tall enough that every row is laid out at the largest text size.
      private func screen(_ category: UIContentSizeCategory = .large, _ rows: [GuestRow]? = nil) throws -> Screen {
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks, height: 3200, category: category)
        screen.controller.setGuestRows(rows ?? guests())
        _ = screen.list
        return screen
      }

      private func guestCell(_ id: String, in screen: Screen) throws -> GuestRowCell {
        _ = screen.list
        let index = try #require(screen.controller.orderedItems.firstIndex(of: .guest(id)), "guest \(id) is not listed")
        return try #require(try screen.cell(index) as? GuestRowCell, "guest \(id) has no cell")
      }

      private func frame(_ view: UIView, in cell: UIView) -> CGRect {
        view.convert(view.bounds, to: cell)
      }

      /// The small text as the content configuration holds it.
      private func smallText(_ cell: GuestRowCell) -> NSAttributedString? {
        (cell.contentConfiguration as? UIListContentConfiguration)?.secondaryAttributedText
      }

      private func width(_ text: String, _ font: UIFont?) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font as Any]).width
      }

      /// Where a label draws its first line's baseline, in the cell: both labels are as tall as their lines, their text
      /// at their top.
      private func firstBaseline(_ label: UILabel, in cell: UIView) -> CGFloat {
        frame(label, in: cell).minY + label.font.ascender
      }

      /// The small text's frame as the system lays it out, in the cell.
      private func smallTextFrame(_ cell: GuestRowCell) throws -> CGRect {
        let content = try #require(cell.contentView as? UIListContentView)
        let guide = try #require(content.secondaryTextLayoutGuide, "the row has no small text")
        return content.convert(guide.layoutFrame, to: cell)
      }

      // MARK: the column

      @Test func the_time_starts_where_a_to_dos_words_start() throws {
        let screen = try screen()
        let todo = try guestCell("s1", in: screen)
        let event = try guestCell("e1", in: screen)
        let column = frame(todo.wordsLabel, in: todo).minX
        let time = frame(event.timeLabel, in: event).minX
        #expect(abs(time - column) <= 0.5, "the time starts at \(time), a to-do's words at \(column)")
        #expect(event.timeLabel.text == "10:30 AM")
      }

      @Test(arguments: [UIContentSizeCategory.extraSmall, .large, .accessibilityExtraExtraExtraLarge])
      func the_titles_line_up_at_every_text_size(category: UIContentSizeCategory) throws {
        let screen = try screen(category)
        let cells = try ["e1", "e2", "e3"].map { try guestCell($0, in: screen) }
        let starts = cells.map { frame($0.wordsLabel, in: $0).minX }
        for start in starts { #expect(abs(start - starts[0]) <= 0.5, "\(category): titles start at \(starts)") }
        let todo = try guestCell("s1", in: screen)
        let column = frame(todo.wordsLabel, in: todo).minX
        for (id, cell) in zip(["e1", "e2", "e3"], cells) {
          let time = frame(cell.timeLabel, in: cell)
          let widestTime = widest.map { width($0, cell.timeLabel.font) }.max() ?? 0
          let title = frame(cell.wordsLabel, in: cell)
          if category.isAccessibilityCategory {
            // The column beside the title would leave it a letter wide: the time is on a line of its own above it, and
            // both start where a to-do's words start.
            #expect(abs(title.minX - column) <= 0.5, "\(category): \(id)'s title at \(title.minX), a to-do's words at \(column)")
            #expect(abs(time.minX - title.minX) <= 0.5, "\(category): \(id)'s time at \(time.minX), its title at \(title.minX)")
            #expect(time.maxY <= title.minY + 0.5, "\(category): \(id)'s time \(time) is not above its title \(title)")
          } else {
            #expect(
              title.minX >= time.minX + widestTime + 8 - 0.5,
              "\(category): \(id)'s title at \(title.minX), its time at \(time)")
            // The column is the widest time, no wider, and the title 8 points after it, no further.
            #expect(
              title.minX <= time.minX + cell.timeLabel.bounds.width + 8 + 0.5,
              "\(category): \(id)'s title at \(title.minX), its time's column ends at \(time.maxX)")
            #expect(
              abs(cell.timeLabel.bounds.width - widestTime) <= 1,
              "\(category): \(id)'s column is \(cell.timeLabel.bounds.width) wide, the widest time \(widestTime)")
            #expect(
              abs(firstBaseline(cell.timeLabel, in: cell) - firstBaseline(cell.wordsLabel, in: cell)) <= 0.5,
              "\(category): \(id)'s time and title are not on one baseline")
          }
          #expect(
            cell.timeLabel.intrinsicContentSize.width <= cell.timeLabel.bounds.width + 0.5,
            "\(category): \(id)'s time is cut (\(cell.timeLabel.intrinsicContentSize.width) in \(cell.timeLabel.bounds.width))")
        }
      }

      @Test func a_long_title_wraps_under_itself() throws {
        let screen = try screen()
        let short = try guestCell("e1", in: screen)
        let long = try guestCell("e3", in: screen)
        let words = frame(long.wordsLabel, in: long)
        let lineHeight = long.wordsLabel.font.lineHeight
        #expect(words.height >= lineHeight * 2 - 0.5, "the long title is \(words.height) tall, a line \(lineHeight)")
        #expect(abs(words.minX - frame(short.wordsLabel, in: short).minX) <= 0.5)
        #expect(words.minX > frame(long.timeLabel, in: long).maxX)
        // The small text is laid out under the unseen words; the drawn words wrap where those do, so never over it.
        let small = try smallTextFrame(long)
        #expect(small.minY >= words.maxY - 0.5, "the small text at \(small.minY) is over the title, which ends at \(words.maxY)")
      }

      @Test func right_to_left_the_time_is_at_the_leading_side() throws {
        // A view's direction follows its semantic content attribute (unspecified: the app's direction), not the trait
        // collection's layout direction: a hosted test's views are made right to left through the appearance proxy.
        UIView.appearance().semanticContentAttribute = .forceRightToLeft
        defer { UIView.appearance().semanticContentAttribute = .unspecified }
        let screen = try Screen.editing(dayBlocks(), tasks: dayTasks, height: 3200)
        defer { screen.window.isHidden = true }
        screen.controller.setGuestRows(guests())
        _ = screen.list
        for id in ["e1", "e2", "e3"] {
          let cell = try guestCell(id, in: screen)
          #expect(cell.effectiveUserInterfaceLayoutDirection == .rightToLeft)
          let time = frame(cell.timeLabel, in: cell)
          let title = frame(cell.wordsLabel, in: cell)
          #expect(time.minX >= title.maxX, "\(id): the time \(time) is not right of the title \(title)")
          #expect(cell.bounds.contains(time) && cell.bounds.contains(title), "\(id): cut by its row")
          #expect(cell.timeLabel.intrinsicContentSize.width <= time.width + 0.5, "\(id): the time is cut")
          let small = try smallTextFrame(cell)
          #expect(small.minY >= title.maxY - 0.5, "\(id): the place is not under the title")
          #expect(abs(small.maxX - title.maxX) <= 0.5, "\(id): the place \(small) does not start where the title does \(title)")
        }
        let todo = try guestCell("s1", in: screen)
        let event = try guestCell("e1", in: screen)
        #expect(
          abs(frame(event.timeLabel, in: event).maxX - frame(todo.wordsLabel, in: todo).maxX) <= 0.5,
          "right to left, the time does not start where a to-do's words start")
      }

      @Test func a_title_is_never_broken_inside_a_word_at_the_largest_size() throws {
        let screen = try screen(.accessibilityExtraExtraExtraLarge)
        let todo = try guestCell("s1", in: screen)
        let event = try guestCell("e1", in: screen)
        let font = event.wordsLabel.font!
        // The lines `Standup with Lu` needs in the full words column (a to-do guest's words, which has no buttons).
        let needed = ("Standup with Lu" as NSString).boundingRect(
          with: CGSize(width: todo.wordsLabel.bounds.width, height: .greatestFiniteMagnitude),
          options: .usesLineFragmentOrigin, attributes: [.font: font], context: nil
        ).height
        let lines = (needed / font.lineHeight).rounded(.up)
        print("GuestKindsTests: at AX5 the words column is \(todo.wordsLabel.bounds.width) wide; `Standup with Lu` needs \(lines) lines")
        let height = event.wordsLabel.bounds.height
        #expect(
          height <= lines * font.lineHeight + 0.5,
          "the title is \(height) tall (\(height / font.lineHeight) lines), its words need \(lines)")
      }

      @Test func the_time_is_tabular_in_its_ink() throws {
        let screen = try screen()
        let e1 = try guestCell("e1", in: screen)
        let font = e1.timeLabel.font
        #expect(abs(width("11:11 AM", font) - width("10:00 AM", font)) <= 0.5, "the time's figures are not tabular")
        #expect(e1.timeLabel.textColor == .secondaryLabel)
        #expect(try guestCell("e2", in: screen).timeLabel.textColor == .tertiaryLabel)
      }

      // MARK: the inks

      /// The colour of the small text's words (after its symbol, if any).
      private func smallTextInk(_ cell: GuestRowCell) throws -> UIColor? {
        let text = try #require(smallText(cell))
        return text.attribute(.foregroundColor, at: text.length - 1, effectiveRange: nil) as? UIColor
      }

      @Test func the_words_take_their_ink() throws {
        let inks: [(GuestRow.Ink, UIColor)] = [(.primary, .label), (.secondary, .secondaryLabel), (.tertiary, .tertiaryLabel)]
        let rows = inks.enumerated().map { index, ink in
          GuestRow(
            id: "i\(index)", place: .after(lineID: "b1"), kind: .line, words: "Words", detail: "Small", spokenKind: "",
            actions: [], wordsInk: ink.0, detailInk: ink.0)
        }
        let screen = try screen(.large, rows)
        for (index, ink) in inks.enumerated() {
          let cell = try guestCell("i\(index)", in: screen)
          #expect(cell.wordsLabel.textColor == ink.1, "\(ink.0)'s words")
          #expect(try smallTextInk(cell) == ink.1, "\(ink.0)'s small text")
        }

        let dimmed = try self.screen()
        dimmed.controller.actingRow = "e1"
        dimmed.window.layoutIfNeeded()
        let e1 = try guestCell("e1", in: dimmed)
        #expect(e1.timeLabel.textColor == .tertiaryLabel, "dimmed, the time")
        #expect(e1.wordsLabel.textColor == .tertiaryLabel, "dimmed, the words")
        #expect(try smallTextInk(e1) == .tertiaryLabel, "dimmed, the small text")
        let text = try #require(smallText(e1))
        #expect(text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == .tertiaryLabel, "the symbol")
      }

      @Test func the_small_text_starts_with_its_symbol() throws {
        let screen = try screen()
        let cell = try guestCell("e1", in: screen)
        let text = try #require(smallText(cell))
        let attachment = try #require(
          text.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment, "the small text has no symbol")
        let expected = UIImage(
          systemName: "arrow.turn.down.right",
          withConfiguration: UIImage.SymbolConfiguration(textStyle: .footnote).withTraitCollection(cell.traitCollection))
        let drawn = try #require(attachment.image, "the attachment has no image")
        #expect(drawn.pngData() == expected?.pngData(), "the symbol is not arrow.turn.down.right at the footnote's size")
        #expect(text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == .tertiaryLabel, "its tint")
        let string = text.string as NSString
        #expect(string.substring(with: NSRange(location: 1, length: 1)) == " ")
        #expect(string.substring(from: 2) == "Thu, Oct 22 · Notes")
        #expect(text.string.last == "s")

        // Nothing of the small text is drawn by another view of the cell than the content's own.
        func labels(in view: UIView) -> [UILabel] {
          view.subviews.flatMap { subview in [subview as? UILabel].compactMap { $0 } + labels(in: subview) }
        }
        let others = labels(in: cell).filter { !$0.isDescendant(of: cell.contentView) }
        #expect(!others.contains { ($0.attributedText?.string ?? $0.text ?? "").contains("Oct 22") })
      }

      // MARK: the label row

      @Test func the_label_row() throws {
        let screen = try screen()
        let label = try guestCell("lab", in: screen)
        let todo = try guestCell("s1", in: screen)
        #expect(label.wordsLabel.font == UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: label.traitCollection))
        #expect(label.wordsLabel.textColor == .secondaryLabel)
        #expect(label.wordsLabel.text == "Events")
        #expect(label.accessibilityTraits == .header)
        #expect(label.accessibilityLabel == "Events")
        let start = frame(label.wordsLabel, in: label).minX
        let column = frame(todo.wordsLabel, in: todo).minX
        #expect(abs(start - column) <= 0.5, "the label starts at \(start), a to-do's words at \(column)")
        #expect(!screen.controller.takesPress(.guest("lab")))
        #expect(!ListPress.press(label), "the label row is highlighted")
      }

      /// At the largest size the label row is as tall as its words and the content's own margins (no taller unseen slot),
      /// still in a to-do's words column. At the default size every row of the list is the list's own minimum height.
      @Test func the_label_row_is_as_short_as_its_words_at_the_largest_size() throws {
        let screen = try screen(.accessibilityExtraExtraExtraLarge)
        let label = try guestCell("lab", in: screen)
        let todo = try guestCell("s1", in: screen)
        let margins = try #require((label.contentConfiguration as? UIListContentConfiguration)?.directionalLayoutMargins)
        let words = ceil(label.wordsLabel.font.lineHeight)
        #expect(
          label.bounds.height <= words + margins.top + margins.bottom + 1,
          "the label row is \(label.bounds.height) tall, its words \(words), its margins \(margins.top) and \(margins.bottom)")
        let start = frame(label.wordsLabel, in: label).minX
        let column = frame(todo.wordsLabel, in: todo).minX
        #expect(abs(start - column) <= 0.5, "the label starts at \(start), a to-do's words at \(column)")
      }

      // MARK: VoiceOver

      @Test func voiceover_reads_the_time_first() throws {
        let screen = try screen()
        let e1 = try guestCell("e1", in: screen)
        #expect(e1.accessibilityLabel == "10:30 AM, Standup with Lu, Thu, Oct 22 · Notes")
        #expect(e1.accessibilityTraits == .button)
        let e2 = try guestCell("e2", in: screen)
        #expect(e2.accessibilityLabel == "All day, Lunch with Kathy, in Notes")
        #expect(e2.accessibilityTraits == [])
      }

      // MARK: a suggestion

      @Test func a_suggestions_look_is_unchanged() throws {
        let screen = try screen()
        let cell = try guestCell("s1", in: screen)
        #expect(cell.wordsLabel.textColor == .secondaryLabel)
        let text = try #require(smallText(cell))
        #expect(text.string == "Thu 11/19", "a suggestion's small text has no symbol")
        #expect(try smallTextInk(cell) == .secondaryLabel)
        #expect(cell.timeLabel.isHidden, "a suggestion has no time")
      }
    }
  }
#endif
