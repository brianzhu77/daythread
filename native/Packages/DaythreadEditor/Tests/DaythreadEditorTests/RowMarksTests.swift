#if canImport(UIKit)
  // Testable for `RowFacts`' memberwise init: a blocker in force with no line cannot be made from a workspace (a link
  // is in force only while its blocker has a live row, which is its line), and the cell's words form is for it.
  @testable import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// The day these tests are drawn on: a Thursday.
  private let today = "2026-11-26"

  /// A to-do as the server sends it, with the dates the marks are read from.
  private func todo(
    _ id: String, title: String = "A to-do", status: String = "open", deadlineOn: String? = nil,
    createdOn: String? = nil
  ) -> JSONValue {
    var object = JSONObject()
    object["id"] = .string(id)
    object["title"] = .string(title)
    object["status"] = .string(status)
    object["paused"] = .bool(false)
    object["deadlineOn"] = deadlineOn.map { .string($0) } ?? .null
    object["attentionOn"] = .null
    if let createdOn { object["createdOn"] = .string(createdOn) }
    return .object(object)
  }

  /// A row of `taskId` on today's page: a plan row for today unless said otherwise.
  private func row(_ id: String, _ taskId: String?, _ words: String, role: String = "plan", planDate: String? = today)
    -> Block
  {
    var props = JSONObject()
    if let taskId { props["taskId"] = .string(taskId) }
    props["role"] = .string(role)
    if let planDate { props["planDate"] = .string(planDate) }
    return block(id, "task", props, text: words)
  }

  private func weekly(_ taskId: String) -> JSONValue {
    var object = JSONObject()
    object["id"] = .string("r-\(taskId)")
    object["taskId"] = .string(taskId)
    object["slot"] = .string(today)
    object["start"] = .string(today)
    object["every"] = .string("week")
    object["interval"] = .number("1")
    object["from"] = .string("schedule")
    return .object(object)
  }

  /// Today's draft, which carried these to-dos onto today's page: a row it applied is not a day chosen for its to-do,
  /// so the to-do is carried since it was first saved.
  private func draft(carrying taskIds: [String]) throws -> Page {
    let items = taskIds.map { #"{"id":"i-\#($0)","taskId":"\#($0)","state":"applied"}"# }.joined(separator: ",")
    var object = JSONObject()
    object["id"] = .string("draft:day:\(today)")
    object["type"] = .string("draft")
    object["date"] = .null
    object["title"] = .string("")
    object["document"] = .string(#"{"status":"ready","items":[\#(items)],"moreOpen":[]}"#)
    return try #require(Page(.object(object)))
  }

  private func link(blocked: String, blocker: String) -> JSONValue {
    var object = JSONObject()
    object["blockedId"] = .string(blocked)
    object["blockerId"] = .string(blocker)
    return .object(object)
  }

  extension OnScreen {
    @MainActor
    @Suite struct RowMarksTests {
      private func cell(_ screen: Screen, _ item: Int) throws -> TodoBlockCell {
        try #require(try screen.cell(item) as? TodoBlockCell, "row \(item) is not a to-do")
      }

      /// The marks a to-do row draws under its words: its list configuration's secondary text.
      private func marks(_ screen: Screen, _ item: Int) throws -> NSAttributedString? {
        (try cell(screen, item).contentConfiguration as? UIListContentConfiguration)?.secondaryAttributedText
      }

      private func color(of marks: NSAttributedString, at offset: Int) -> UIColor? {
        marks.attribute(.foregroundColor, at: offset, effectiveRange: nil) as? UIColor
      }

      private func isRepeatSymbol(_ marks: NSAttributedString, at offset: Int) -> Bool {
        guard let attachment = marks.attribute(.attachment, at: offset, effectiveRange: nil) as? NSTextAttachment,
          let image = attachment.image
        else { return false }
        return image.isSymbolImage && String(describing: image).contains("repeat")
      }

      @Test func each_mark_is_drawn_when_it_applies_and_not_otherwise() throws {
        let screen = try Screen.editing(
          [
            row("due", "k-due", "Pay the rent"),
            row("late", "k-late", "Send the form"),
            row("since", "k-since", "Fix the shelf"),
            row("rep", "k-rep", "Water the plants"),
            row("cx", "k-cx", "Return the parcel"),
            row("plain", "k-plain", "Call the bank"),
            row("all", "k-all", "Book the flights"),
          ],
          tasks: [
            todo("k-due", deadlineOn: "2026-11-27"), todo("k-late", deadlineOn: "2026-11-23"),
            todo("k-since", createdOn: "2026-11-03"), todo("k-rep"), todo("k-cx", status: "cancelled"),
            todo("k-plain"), todo("k-all", deadlineOn: "2026-11-27", createdOn: "2026-11-03"),
          ],
          today: today, pages: [try draft(carrying: ["k-since", "k-all"])],
          rest: [("todoRepeats", .array([weekly("k-rep"), weekly("k-all")]))])

        let due = try #require(try marks(screen, 0))
        #expect(due.string == "Due tomorrow")
        #expect(color(of: due, at: 0) == .secondaryLabel)
        let font = due.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
        #expect(
          font?.fontDescriptor.object(forKey: .textStyle) as? UIFont.TextStyle == .footnote, "the marks are footnote")

        let late = try #require(try marks(screen, 1))
        #expect(late.string == "Was due Mon")
        #expect(color(of: late, at: 0) == .systemRed, "a passed Due date is red")

        #expect(try marks(screen, 2)?.string == "Since Nov 3")

        let repeats = try #require(try marks(screen, 3))
        #expect(repeats.length == 1)
        #expect(isRepeatSymbol(repeats, at: 0), "the repeat mark is the repeat symbol")

        #expect(try marks(screen, 4)?.string == "Cancelled")

        // The same row without any of these facts draws no secondary text.
        #expect(try marks(screen, 5) == nil)

        // Several marks share the line, a middle dot between them.
        let all = try #require(try marks(screen, 6))
        #expect(all.string == "Due tomorrow · Since Nov 3 · \u{FFFC}")
        #expect(isRepeatSymbol(all, at: all.length - 1))
      }

      @Test func blocked_by_is_a_line_of_its_own() throws {
        let screen = try Screen.editing(
          [
            row("one", "k-one", "Paint the hall"),
            row("two", "k-two", "Hang the pictures"),
            row("due", "k-due", "Move the sofa"),
            row("paint", "k-paint", "Buy paint"),
            row("brush", "k-brush", "Buy brushes"),
          ],
          tasks: [
            todo("k-one"), todo("k-two"), todo("k-due", deadlineOn: "2026-11-27"),
            todo("k-paint", title: "Buy paint"), todo("k-brush", title: "Buy brushes"),
          ],
          today: today,
          rest: [
            (
              "links",
              .array([
                link(blocked: "k-one", blocker: "k-paint"), link(blocked: "k-two", blocker: "k-paint"),
                link(blocked: "k-two", blocker: "k-brush"), link(blocked: "k-due", blocker: "k-paint"),
              ])
            )
          ])
        #expect(try marks(screen, 0)?.string == "Blocked by Buy paint")
        #expect(try marks(screen, 1)?.string == "Blocked by 2")
        #expect(try marks(screen, 2)?.string == "Due tomorrow\nBlocked by Buy paint")
        #expect(try marks(screen, 3) == nil)
      }

      @Test func reference_and_moved_to_only_at_regular_width() throws {
        let tomorrow = try makePage(
          [row("later", "k-moved", "Clean the oven", planDate: "2026-11-27")], id: "day:2026-11-27",
          date: "2026-11-27", type: "daily")
        let screen = try Screen.editing(
          [
            row("ref", "k-ref", "Read the lease", role: "reference", planDate: nil),
            row("moved", "k-moved", "Clean the oven"),
          ],
          tasks: [todo("k-ref"), todo("k-moved")], today: today, pages: [tomorrow])
        #expect(try marks(screen, 0) == nil)
        #expect(try marks(screen, 1) == nil)

        // The same rows, the window turned to regular width: no new rows, the cells draw by their own size class.
        screen.window.traitOverrides.horizontalSizeClass = .regular
        screen.window.layoutIfNeeded()
        #expect(try marks(screen, 0)?.string == "Reference")
        #expect(try marks(screen, 1)?.string == "Moved to Fri 11/27")

        screen.window.traitOverrides.horizontalSizeClass = .compact
        screen.window.layoutIfNeeded()
        #expect(try marks(screen, 0) == nil)
        #expect(try marks(screen, 1) == nil)
      }

      @Test func a_done_row_draws_no_marks() throws {
        let screen = try Screen.editing(
          [row("done", "k-done", "Pay the rent")],
          tasks: [todo("k-done", status: "done", deadlineOn: "2026-11-23", createdOn: "2026-11-03")],
          today: today, rest: [("todoRepeats", .array([weekly("k-done")]))])
        #expect(try marks(screen, 0) == nil)
      }

      @Test func a_to_do_typed_and_not_saved_draws_none() throws {
        // Its row names a to-do the workspace does not hold yet, or none.
        let screen = try Screen.editing(
          [row("n1", "editor-task:n1", "Water the plants"), row("n2", nil, "Feed the cat")], today: today)
        #expect(try marks(screen, 0) == nil)
        #expect(try marks(screen, 1) == nil)
        #expect(try cell(screen, 0).accessibilityElements as? [UIView] == [try cell(screen, 0).circle, try screen.line(0)])
      }

      @Test func the_marks_are_one_element_after_the_words() throws {
        let screen = try Screen.editing(
          [row("all", "k-all", "Book the flights"), row("paint", "k-paint", "Buy paint")],
          tasks: [todo("k-all", deadlineOn: "2026-11-27", createdOn: "2026-11-03"), todo("k-paint", title: "Buy paint")],
          today: today, pages: [try draft(carrying: ["k-all"])],
          rest: [
            ("todoRepeats", .array([weekly("k-all")])), ("links", .array([link(blocked: "k-all", blocker: "k-paint")])),
          ])
        let cell = try cell(screen, 0)
        let elements = try #require(cell.accessibilityElements)
        #expect(elements.count == 5)
        #expect(elements.first as? UIView === cell.circle)
        #expect(elements.dropFirst().first as? UIView === cell.line)
        let marks = try #require(elements.dropFirst(2).first as? UIAccessibilityElement)
        #expect(marks.accessibilityLabel == "Due tomorrow, Since Nov 3")
        #expect(!marks.accessibilityFrameInContainerSpace.isEmpty)
        let repeats = try #require(elements.dropFirst(3).first as? UIAccessibilityElement)
        #expect(repeats.accessibilityLabel == "Repeats every week")
        let blocked = try #require(elements.last as? UIAccessibilityElement)
        #expect(blocked.accessibilityLabel == "Blocked by Buy paint")
        #expect(cell.circle.accessibilityLabel == "Complete Book the flights")
      }

      @Test func the_marks_element_is_where_the_marks_are_on_the_screen() throws {
        // VoiceOver draws its cursor at, and UI automation finds the element by, `accessibilityFrame`, the frame in
        // the screen's coordinates; an element whose frame there is empty is passed over.
        let screen = try Screen.editing(
          [row("rent", "k-rent", "Pay the rent")], tasks: [todo("k-rent", deadlineOn: "2026-11-27")], today: today)
        let cell = try cell(screen, 0)
        let marks = try #require(cell.accessibilityElements?.last as? UIAccessibilityElement)
        let inCell = marks.accessibilityFrameInContainerSpace
        #expect(!inCell.isEmpty)
        #expect(!marks.accessibilityFrame.isEmpty)
        #expect(marks.accessibilityFrame == UIAccessibility.convertToScreenCoordinates(inCell, in: cell))
      }

      @Test func at_the_largest_text_size_and_in_landscape_the_marks_wrap_and_nothing_is_cut() throws {
        let blocker = "Buy paint, brushes and tape for the hallway, the kitchen and the stairs"
        let screen = try Screen.editing(
          [
            row("all", "k-all", "Book the flights"), row("plain", "k-plain", "Call the bank"),
            row("paint", "k-paint", "Buy paint"),
          ],
          tasks: [
            todo("k-all", deadlineOn: "2026-11-27", createdOn: "2026-11-03"), todo("k-plain"),
            todo("k-paint", title: blocker),
          ],
          width: 874, height: 402, category: .accessibilityExtraExtraExtraLarge, today: today,
          pages: [try draft(carrying: ["k-all"])],
          rest: [
            ("todoRepeats", .array([weekly("k-all")])), ("links", .array([link(blocked: "k-all", blocker: "k-paint")])),
          ])
        let cell = try cell(screen, 0)
        let content = try #require(cell.contentView as? UIListContentView)
        let guide = try #require(content.secondaryTextLayoutGuide)
        let frame = content.convert(guide.layoutFrame, to: cell)
        let footnote = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: cell.traitCollection)
        #expect(frame.height > footnote.lineHeight * 2.5, "the marks and Blocked by wrap onto more lines")
        #expect(cell.bounds.insetBy(dx: -0.5, dy: -0.5).contains(frame), "no part of the marks lies outside the row")
        let words = cell.line.convert(cell.line.bounds, to: cell)
        #expect(words.maxY <= frame.minY + 0.5, "the words keep the first line, the marks are under them")
        let width = cell.line.bounds.width

        screen.list.scrollToItem(at: IndexPath(item: 1, section: 0), at: .top, animated: false)
        let plain = try self.cell(screen, 1)
        #expect(try marks(screen, 1) == nil)
        #expect(abs(plain.line.bounds.width - width) < 0.5, "the words keep their width")
      }

      @Test func typing_in_a_row_with_marks_redraws_nothing_else() throws {
        let screen = try Screen.editing(
          [row("due", "k-due", "Pay the rent"), row("late", "k-late", "Send the form"), block("p", "paragraph", text: "Notes")],
          tasks: [todo("k-due", deadlineOn: "2026-11-27"), todo("k-late", deadlineOn: "2026-11-23")], today: today)
        let line = try screen.focus(0)
        let others = [try screen.cell(1), try screen.cell(2)]
        let before = [try marks(screen, 0), try marks(screen, 1)]
        let snapshots = screen.controller.appliedSnapshots
        for character in " now" { line.insertText(String(character)) }
        screen.window.layoutIfNeeded()
        #expect(try screen.words()[0] == "Pay the rent now")
        #expect(screen.controller.appliedSnapshots == snapshots, "no snapshot is applied for a keystroke")
        #expect(try screen.cell(1) === others[0])
        #expect(try screen.cell(2) === others[1])
        #expect(try marks(screen, 0) == before[0])
        #expect(try marks(screen, 1) == before[1])
        #expect(line.isFirstResponder)
      }

      @Test func the_marks_follow_today() throws {
        let screen = try Screen.editing(
          [row("due", "k-due", "Pay the rent"), block("p", "paragraph", text: "Notes")],
          tasks: [todo("k-due", deadlineOn: "2026-11-27")], today: today)
        #expect(try marks(screen, 0)?.string == "Due tomorrow")
        // The caret is in the row whose facts change: it is redrawn in place, and keeps the caret and the keyboard.
        let line = try screen.focus(0, at: 3)
        let cell = try cell(screen, 0)
        screen.controller.today = LocalDate("2026-11-27")
        screen.window.layoutIfNeeded()
        #expect(try marks(screen, 0)?.string == "Due today")
        #expect(try screen.cell(0) === cell, "the row keeps its cell")
        #expect(line.isFirstResponder)
        #expect(line.selectedRange == NSRange(location: 3, length: 0))
        #expect(screen.controller.redrawnRows == ["due"], "only the row whose facts changed is redrawn")

        screen.controller.today = nil
        screen.window.layoutIfNeeded()
        #expect(try marks(screen, 0) == nil, "without today a row draws no facts")
      }

      // MARK: the circle

      /// The middle of the words' first line, in the cell's coordinates, as the text view lays it out.
      private func firstLineMidline(of cell: TodoBlockCell) throws -> CGFloat {
        let line = cell.line
        let manager = try #require(line.textLayoutManager)
        var midline: CGFloat?
        manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: [.ensuresLayout]) {
          fragment in
          if let first = fragment.textLineFragments.first {
            midline = fragment.layoutFragmentFrame.minY + first.typographicBounds.midY
          }
          return false
        }
        return line.convert(CGPoint(x: 0, y: try #require(midline)), to: cell).y
      }

      @Test(arguments: [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
      func the_circle_is_level_with_the_words_first_line(category: UIContentSizeCategory) throws {
        let screen = try Screen.editing(
          [
            row("due", "k-due", "Pay the rent"),
            row("all", "k-all", "Book the flights"),
            row("plain", "k-plain", "Call the bank"),
            row("long", "k-long", "Book the flights for the trip in December and the hotel near the station"),
            row("paint", "k-paint", "Buy paint"),
          ],
          tasks: [
            todo("k-due", deadlineOn: "2026-11-27"), todo("k-all", deadlineOn: "2026-11-27", createdOn: "2026-11-03"),
            todo("k-plain"), todo("k-long"), todo("k-paint", title: "Buy paint"),
          ],
          height: 3000, category: category, today: today, pages: [try draft(carrying: ["k-all"])],
          rest: [
            ("todoRepeats", .array([weekly("k-all")])), ("links", .array([link(blocked: "k-all", blocker: "k-paint")])),
          ])
        #expect(try marks(screen, 0) != nil)
        #expect(try marks(screen, 1)?.string.contains("\n") == true, "the second row has three lines")
        #expect(try marks(screen, 2) == nil)
        #expect(try marks(screen, 3) == nil)
        let long = try cell(screen, 3)
        let bodyLine = UIFont.preferredFont(forTextStyle: .body, compatibleWith: long.traitCollection).lineHeight
        #expect(long.line.bounds.height > bodyLine * 1.5, "the long words wrap")

        var offsets: [CGFloat] = []
        for item in 0..<4 {
          let cell = try cell(screen, item)
          let midline = try firstLineMidline(of: cell)
          #expect(
            abs(cell.circle.center.y - midline) < 1,
            "row \(item): the circle's centre \(cell.circle.center.y) is level with the first line's middle \(midline)")
          offsets.append(cell.circle.center.y - cell.line.frame.minY)
        }
        // One rule for every row: the same offset from the row's own first line.
        #expect(offsets.allSatisfy { abs($0 - offsets[0]) < 0.5 }, "offsets from the first line: \(offsets)")
        #expect(try cell(screen, 0).circle.bounds.width >= 44, "the touch target is kept")
      }

      /// Within a pixel of the middle of the first line as laid out, for words in a fallback font (Chinese, emoji),
      /// drawn or typed. Plain Chinese is laid out at the body line's height; a chip whose words fall back (a page
      /// titled in Chinese) makes the line taller, and the circle follows it.
      @Test(arguments: [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
      func the_circle_is_level_with_a_first_line_in_a_fallback_font(category: UIContentSizeCategory) throws {
        let list = try #require(
          Page(.object([
            "id": .string("shop"), "type": .string("document"), "date": .null, "title": .string("购物清单"),
            "document": .string("[]"),
          ])))
        let reference: JSONValue = .object([
          "type": .string("pageRef"), "props": .object(["pageId": .string("shop"), "refId": .string("r")]),
        ])
        var chip = row("chip", "k-chip", "")
        chip.content = .array([reference, run(" for the weekend")])
        let screen = try Screen.editing(
          [
            row("zh", "k-zh", "今天下午去银行办事，顺便买菜和水果，晚上做饭"),
            row("mixed", "k-mixed", "Buy 牛奶 and bread"),
            row("emoji", "k-emoji", "🎂 Order the cake"),
            chip,
            row("typed", "k-typed", "Call"),
          ],
          tasks: [
            todo("k-zh", deadlineOn: "2026-11-27"), todo("k-mixed"), todo("k-emoji"), todo("k-chip"), todo("k-typed"),
          ],
          height: 3000, category: category, today: today, pages: [list])
        let pixel = 1 / screen.window.screen.scale + 0.01
        for item in 0..<4 {
          let cell = try cell(screen, item)
          let midline = try firstLineMidline(of: cell)
          #expect(
            abs(cell.circle.center.y - midline) < pixel,
            "row \(item): the circle's centre \(cell.circle.center.y) is level with the first line's middle \(midline)")
        }
        // Chinese typed at the start of a Latin line.
        let line = try screen.focus(4, at: 0)
        line.insertText("打电话 ")
        screen.window.layoutIfNeeded()
        let typed = try cell(screen, 4)
        let midline = try firstLineMidline(of: typed)
        #expect(abs(typed.circle.center.y - midline) < pixel, "typed: \(typed.circle.center.y) against \(midline)")
      }

      // MARK: facts that change while he composes

      @Test func facts_that_change_while_he_composes_are_drawn_when_he_commits() throws {
        let screen = try Screen.editing(
          [row("due", "k-due", "Pay the rent"), block("p", "paragraph", text: "Notes")],
          tasks: [todo("k-due", deadlineOn: "2026-11-27")], today: today)
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        let line = try screen.focus(0)
        line.setMarkedText("今", selectedRange: NSRange(location: 1, length: 0))
        screen.controller.today = LocalDate("2026-11-27")
        screen.window.layoutIfNeeded()
        #expect(try marks(screen, 0)?.string == "Due tomorrow", "the row being composed in is not redrawn")
        let cell = try cell(screen, 0)
        line.unmarkText()
        screen.window.layoutIfNeeded()
        #expect(try marks(screen, 0)?.string == "Due today")
        #expect(try screen.cell(0) === cell)
        #expect(line.isFirstResponder)
        #expect(line.selectedRange == NSRange(location: 13, length: 0))
        #expect(try screen.words()[0] == "Pay the rent今")
        #expect(reports == 1, "only the composition's commit is reported")
      }

      @Test func facts_that_change_while_he_composes_nothing_are_drawn_when_it_ends() throws {
        let screen = try Screen.editing(
          [row("due", "k-due", "Pay the rent"), block("p", "paragraph", text: "Notes")],
          tasks: [todo("k-due", deadlineOn: "2026-11-27")], today: today)
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        let line = try screen.focus(0, at: 3)
        line.setMarkedText("x", selectedRange: NSRange(location: 1, length: 0))
        screen.controller.today = LocalDate("2026-11-27")
        line.setMarkedText("", selectedRange: NSRange(location: 0, length: 0))
        line.unmarkText()
        screen.window.layoutIfNeeded()
        #expect(try marks(screen, 0)?.string == "Due today")
        #expect(line.isFirstResponder)
        #expect(line.selectedRange == NSRange(location: 3, length: 0))
        #expect(reports == 0)
      }

      @Test func facts_changed_from_outside_while_he_composes_are_drawn_when_he_commits() throws {
        let screen = try Screen.editing(
          [row("due", "k-due", "Pay the rent"), block("p", "paragraph", text: "Notes")],
          tasks: [todo("k-due", deadlineOn: "2026-11-27")], today: today)
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        let line = try screen.focus(0)
        line.setMarkedText("今", selectedRange: NSRange(location: 1, length: 0))
        // The server sets the row's plan day to the Due day.
        let moved = try makePage(
          [row("due", "k-due", "Pay the rent", planDate: "2026-11-27"), block("p", "paragraph", text: "Notes")],
          id: "day:\(today)", date: today, type: "daily")
        screen.controller.replace(
          document: moved.document,
          in: try makeWorkspace(pages: [moved], tasks: [todo("k-due", deadlineOn: "2026-11-27")]))
        screen.window.layoutIfNeeded()
        #expect(try marks(screen, 0)?.string == "Due tomorrow", "the row being composed in is not redrawn")
        line.unmarkText()
        screen.window.layoutIfNeeded()
        #expect(try marks(screen, 0)?.string == "Due that day")
        #expect(line.isFirstResponder)
        #expect(line.selectedRange == NSRange(location: 13, length: 0))
        #expect(try screen.words()[0] == "Pay the rent今")
        #expect(reports == 1)
      }

      // MARK: the marks element

      @Test func a_reused_cell_speaks_for_the_row_it_now_shows() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let cell = TodoBlockCell(frame: CGRect(x: 0, y: 0, width: 390, height: 80))
        window.addSubview(cell)
        let day = try #require(LocalDate(today))
        let page = try makePage(
          [
            row("due", "k-due", "Pay the rent"), row("plain", "k-plain", "Call the bank"),
            row("paint", "k-paint", "Buy paint"),
          ], id: "day:\(day.value)", date: day.value, type: "daily")
        // The first row repeats and is blocked: its marks element speaks neither, each being an element of its own.
        let workspace = try makeWorkspace(
          pages: [page],
          tasks: [todo("k-due", deadlineOn: "2026-11-27"), todo("k-plain"), todo("k-paint", title: "Buy paint")],
          rest: [
            ("todoRepeats", .array([weekly("k-due")])), ("links", .array([link(blocked: "k-due", blocker: "k-paint")])),
          ])
        let rows = BlockRows.rows(for: page, in: workspace, today: day)
        func show(_ row: BlockRow) {
          guard case .todo(let taskId, let status, _, let facts) = row.kind else { return }
          cell.configure(
            status: status, facts: facts, canBeTicked: true, depth: 0, text: AttributedString("words"),
            editable: true, rowID: row.id, taskId: taskId, delegate: nil, onTick: {})
          cell.updateConfiguration(using: cell.configurationState)
          let height = cell.systemLayoutSizeFitting(
            CGSize(width: 390, height: 0), withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
          ).height
          cell.frame = CGRect(x: 0, y: 0, width: 390, height: height)
          cell.layoutIfNeeded()
        }
        // The marks paragraph's rect, as the replica lays out the marks drawn now, in the cell's space.
        func marksFrame() throws -> CGRect {
          try #require(try replicaRects(of: cell).marks, "the replica finds no marks paragraph")
        }
        func check(hasMarks: Bool, label: String?) throws {
          let elements = try #require(cell.accessibilityElements)
          #expect(elements.count == (hasMarks ? 5 : 2))
          guard hasMarks, let marks = elements.dropFirst(2).first as? UIAccessibilityElement else { return }
          #expect(marks.accessibilityLabel == label)
          #expect((elements.dropFirst(3).first as? UIAccessibilityElement)?.accessibilityLabel == "Repeats every week")
          #expect((elements.last as? UIAccessibilityElement)?.accessibilityLabel == "Blocked by Buy paint")
          let frame = try marksFrame()
          #expect(!frame.isEmpty)
          #expect(close(marks.accessibilityFrameInContainerSpace, frame), "\(marks.accessibilityFrameInContainerSpace)")
        }
        show(rows[0])
        try check(hasMarks: true, label: "Due tomorrow")
        show(rows[1])
        try check(hasMarks: false, label: nil)
        show(rows[0])
        try check(hasMarks: true, label: "Due tomorrow")

        // Other marks of the same height: the frame is the line's as drawn now, without the cell laid out again.
        let later = BlockRows.rows(for: page, in: workspace, today: LocalDate("2026-11-27"))
        guard case .todo(let taskId, let status, _, let facts) = later[0].kind else { return }
        cell.configure(
          status: status, facts: facts, canBeTicked: true, depth: 0, text: AttributedString("words"), editable: true,
          rowID: later[0].id, taskId: taskId, delegate: nil, onTick: {})
        cell.updateConfiguration(using: cell.configurationState)
        cell.contentView.layoutIfNeeded()
        let marks = try #require(cell.accessibilityElements?.dropFirst(2).first as? UIAccessibilityElement)
        #expect(marks.accessibilityLabel == "Due today")
        #expect(close(marks.accessibilityFrameInContainerSpace, try marksFrame()))
      }

      // MARK: the repeat mark and the `Blocked by` line as controls

      /// `rect`'s four edges within half a point of `other`'s.
      private func close(_ rect: CGRect, _ other: CGRect, within limit: CGFloat = 0.5) -> Bool {
        abs(rect.minX - other.minX) <= limit && abs(rect.minY - other.minY) <= limit
          && abs(rect.maxX - other.maxX) <= limit && abs(rect.maxY - other.maxY) <= limit
      }

      /// The replica's rects for the marks the cell draws now, in the cell's space: worked out here from the
      /// configuration and the guide, not read from the cell.
      private func replicaRects(of cell: TodoBlockCell) throws -> MarksReplica.Rects {
        let content = try #require(cell.contentView as? UIListContentView)
        let configuration = try #require(cell.contentConfiguration as? UIListContentConfiguration)
        let marks = try #require(configuration.secondaryAttributedText, "the row draws no marks")
        let guide = content.convert(try #require(content.secondaryTextLayoutGuide).layoutFrame, to: cell)
        let width = try #require(MarksReplica.availableWidth(in: content))
        let rects = MarksReplica.rects(
          of: marks, width: width, lineBreakMode: configuration.secondaryTextProperties.lineBreakMode,
          numberOfLines: configuration.secondaryTextProperties.numberOfLines)
        func inCell(_ rect: CGRect?) -> CGRect? { rect?.offsetBy(dx: guide.minX, dy: guide.minY) }
        return MarksReplica.Rects(
          marks: inCell(rects.marks), repeatMark: inCell(rects.repeatMark), blockedBy: inCell(rects.blockedBy))
      }

      /// The band the controls lie in (D53): from the words' bottom to the cell's bottom, or to the plan button's top
      /// when it stands under the marks.
      private func band(of cell: TodoBlockCell) -> (top: CGFloat, bottom: CGFloat, planUnder: Bool) {
        let words = cell.line.convert(cell.line.bounds, to: cell)
        let plan = cell.planButton.isHidden ? nil : cell.planButton.frame
        let planUnder = plan.map { $0.minY >= words.maxY - 0.5 } ?? false
        return (words.maxY, planUnder ? plan!.minY : cell.bounds.maxY, planUnder)
      }

      /// The element's frame in the cell's space, from the frame VoiceOver reads (the screen's).
      private func frameInCell(_ element: UIAccessibilityElement, of cell: TodoBlockCell) -> CGRect {
        // The screen's frame of the cell's origin gives the offset; the test windows are not scaled.
        let origin = UIAccessibility.convertToScreenCoordinates(CGRect(x: 0, y: 0, width: 1, height: 1), in: cell)
        return element.accessibilityFrame.offsetBy(dx: -origin.minX, dy: -origin.minY)
      }

      private func colour(of marks: NSAttributedString?, at offset: Int) -> UIColor? {
        marks.flatMap { $0.attribute(.foregroundColor, at: offset, effectiveRange: nil) as? UIColor }
      }

      private func drawnMarks(of cell: TodoBlockCell) -> NSAttributedString? {
        (cell.contentConfiguration as? UIListContentConfiguration)?.secondaryAttributedText
      }

      /// `Book the flights`: Due tomorrow, Since Nov 3, the repeat, and `Blocked by Buy paint` (its blocker's row on
      /// the same page).
      private func bookTheFlights(category: UIContentSizeCategory = .large) throws -> Screen {
        try Screen.editing(
          [row("all", "k-all", "Book the flights"), row("paint", "k-paint", "Buy paint")],
          tasks: [todo("k-all", deadlineOn: "2026-11-27", createdOn: "2026-11-03"), todo("k-paint", title: "Buy paint")],
          category: category, today: today, pages: [try draft(carrying: ["k-all"])],
          rest: [
            ("todoRepeats", .array([weekly("k-all")])), ("links", .array([link(blocked: "k-all", blocker: "k-paint")])),
          ])
      }

      /// A cell in a window of its own, configured directly as the list would, its row's facts read from `workspace`.
      @MainActor private final class LoneCell {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let cell = TodoBlockCell(frame: CGRect(x: 0, y: 0, width: 390, height: 80))
        /// Every report the cell attempted, taken or refused.
        var reported: [RowRequest.Kind] = []
        var lines: [Blocker.Line] = []
        /// What the row's report answers: false refuses it, as the list does while actions are held.
        var takesReports = true

        init() {
          window.makeKeyAndVisible()
          window.addSubview(cell)
        }

        func show(_ row: BlockRow, facts: RowFacts? = nil) {
          guard case .todo(let taskId, let status, _, let rowFacts) = row.kind else { return }
          cell.configure(
            status: status, facts: facts ?? rowFacts, canBeTicked: true, depth: 0, text: AttributedString("words"),
            editable: true, rowID: row.id, taskId: taskId, delegate: nil, onTick: {},
            onRowAction: { [weak self] kind in
              self?.reported.append(kind)
              return self?.takesReports ?? false
            },
            onLineRequested: { [weak self] line in self?.lines.append(line) })
          cell.updateConfiguration(using: cell.configurationState)
          let height = cell.systemLayoutSizeFitting(
            CGSize(width: 390, height: 0), withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
          ).height
          cell.frame = CGRect(x: 0, y: 0, width: 390, height: height)
          cell.layoutIfNeeded()
        }

        func close() { window.isHidden = true }
      }

      @Test func the_repeat_control_hands_edit_repeat_to_the_rows_report() throws {
        let lone = LoneCell()
        defer { lone.close() }
        let day = try #require(LocalDate(today))
        let page = try makePage(
          [row("rep", "k-rep", "Water the plants"), row("plain", "k-plain", "Call the bank")], id: "day:\(today)",
          date: today, type: "daily")
        let workspace = try makeWorkspace(
          pages: [page], tasks: [todo("k-rep"), todo("k-plain")], rest: [("todoRepeats", .array([weekly("k-rep")]))])
        let rows = BlockRows.rows(for: page, in: workspace, today: day)
        lone.show(rows[0])
        #expect(!lone.cell.repeatControl.isHidden)
        touch(lone.cell.repeatControl)
        #expect(lone.reported == [.action(.editRepeat)])

        // The cell given another row, one that does not repeat: a tap left over reports nothing.
        lone.show(rows[1])
        touch(lone.cell.repeatControl)
        #expect(lone.reported == [.action(.editRepeat)], "nothing more is reported")
        #expect(lone.cell.repeatControl.isHidden)
      }

      /// Today's page with `Water the plants` and `Feed the cat`, both repeating weekly, read as the list reads them.
      private func twoRepeatingRows() throws -> [BlockRow] {
        let page = try makePage(
          [row("water", "k-water", "Water the plants"), row("cat", "k-cat", "Feed the cat")], id: "day:\(today)",
          date: today, type: "daily")
        let workspace = try makeWorkspace(
          pages: [page], tasks: [todo("k-water"), todo("k-cat")],
          rest: [("todoRepeats", .array([weekly("k-water"), weekly("k-cat")]))])
        return BlockRows.rows(for: page, in: workspace, today: try #require(LocalDate(today)))
      }

      /// A tap on a control as near as a hosted test gets to a touch: the events UIKit sends a plain `UIControl` for a
      /// touch that ends inside it, `.touchDown` then `.touchUpInside`, and never `.primaryActionTriggered`, which UIKit
      /// does not send for one (measured on 3749: a real tap on the repeat mark highlighted it and opened nothing). A
      /// bare `UITouch` cannot drive `touchesBegan` here (it needs the system's event; measured).
      private func touch(_ control: UIControl, ending end: UIControl.Event = .touchUpInside) {
        control.sendActions(for: .touchDown)
        control.sendActions(for: end)
      }

      @Test func a_touch_that_ends_inside_the_repeat_control_reports_once() throws {
        let lone = LoneCell()
        defer { lone.close() }
        lone.show(try twoRepeatingRows()[0])
        touch(lone.cell.repeatControl)
        #expect(lone.reported == [.action(.editRepeat)], "one report for one tap")
      }

      @Test(arguments: [UIControl.Event.touchUpOutside, .touchCancel])
      func a_touch_that_ends_outside_or_is_cancelled_reports_nothing(end: UIControl.Event) throws {
        let lone = LoneCell()
        defer { lone.close() }
        lone.show(try twoRepeatingRows()[0])
        touch(lone.cell.repeatControl, ending: end)
        #expect(lone.reported.isEmpty)
        // And leaves nothing behind: the next tap is one report.
        touch(lone.cell.repeatControl)
        #expect(lone.reported == [.action(.editRepeat)])
      }

      @Test func a_press_begun_on_one_repeating_row_reports_nothing_once_the_cell_shows_another() throws {
        let lone = LoneCell()
        defer { lone.close() }
        let rows = try twoRepeatingRows()
        lone.show(rows[0])
        lone.cell.repeatControl.sendActions(for: .touchDown)

        // The cell given another row that repeats too, while the finger is still down on the first one's mark.
        lone.show(rows[1])
        #expect(!lone.cell.repeatControl.isHidden, "the second row draws its repeat mark")
        // A release inside, as UIKit sends it for a plain control: `.touchUpInside` alone.
        lone.cell.repeatControl.sendActions(for: .touchUpInside)
        #expect(lone.reported.isEmpty, "nothing is reported for a row the cell no longer shows")
      }

      @Test func a_press_that_ended_leaves_no_owner_behind() throws {
        let lone = LoneCell()
        defer { lone.close() }
        let rows = try twoRepeatingRows()
        lone.show(rows[0])
        lone.cell.repeatControl.sendActions(for: .touchDown)
        lone.show(rows[1])
        // The press begun on the first row ends inside; then a keyboard's activation, with no touch-down, is the
        // second row's.
        lone.cell.repeatControl.sendActions(for: .touchUpInside)
        lone.cell.repeatControl.sendActions(for: .primaryActionTriggered)
        #expect(lone.reported == [.action(.editRepeat)], "the activation is the row the cell shows")
      }

      @Test(arguments: [UIControl.Event.touchUpOutside, .touchCancel])
      func a_press_ended_outside_or_cancelled_leaves_no_owner_behind(end: UIControl.Event) throws {
        let lone = LoneCell()
        defer { lone.close() }
        let rows = try twoRepeatingRows()
        lone.show(rows[0])
        lone.cell.repeatControl.sendActions(for: .touchDown)
        lone.show(rows[1])
        // The press begun on the first row ends outside or is cancelled; then a keyboard's activation, with no
        // touch-down, is the second row's, not left to a stale owner.
        lone.cell.repeatControl.sendActions(for: end)
        #expect(lone.reported.isEmpty)
        lone.cell.repeatControl.sendActions(for: .primaryActionTriggered)
        #expect(lone.reported == [.action(.editRepeat)], "the activation is the row the cell shows")
      }

      /// Today's page with `Paint the hall` and `Sweep the hall`, each blocked by `Buy paint` on the same page: two rows
      /// whose `Blocked by` line is a button (one blocker on a live day page), read as the list reads them.
      private func twoRowsBlockedByPaint() throws -> (rows: [BlockRow], paint: Blocker.Line) {
        let page = try makePage(
          [row("one", "k-one", "Paint the hall"), row("two", "k-two", "Sweep the hall"), row("paint", "k-paint", "Buy paint")],
          id: "day:\(today)", date: today, type: "daily")
        let workspace = try makeWorkspace(
          pages: [page], tasks: [todo("k-one"), todo("k-two"), todo("k-paint", title: "Buy paint")],
          rest: [
            ("links", .array([link(blocked: "k-one", blocker: "k-paint"), link(blocked: "k-two", blocker: "k-paint")]))
          ])
        let rows = BlockRows.rows(for: page, in: workspace, today: try #require(LocalDate(today)))
        return (rows, Blocker.Line(pageId: "day:\(today)", blockId: "paint", day: LocalDate(today)))
      }

      @Test(arguments: [UIControl.Event.touchUpOutside, .touchCancel])
      func a_press_on_the_line_ended_outside_or_cancelled_leaves_no_owner_behind(end: UIControl.Event) throws {
        let lone = LoneCell()
        defer { lone.close() }
        let (rows, paint) = try twoRowsBlockedByPaint()
        lone.show(rows[0])
        #expect(!lone.cell.blockedControl.isHidden && !lone.cell.blockedControl.showsMenuAsPrimaryAction, "a button")
        lone.cell.blockedControl.sendActions(for: .touchDown)
        lone.show(rows[1])
        lone.cell.blockedControl.sendActions(for: end)
        #expect(lone.lines.isEmpty)
        // A keyboard's activation, with no touch-down, is the row the cell shows.
        lone.cell.blockedControl.sendActions(for: .primaryActionTriggered)
        #expect(lone.lines == [paint], "the activation is the row the cell shows")
      }

      /// A press begun on one row's line and released inside after the cell shows another, driven by `.touchDown` then
      /// `.touchUpInside`: on a button, `.touchUpInside` sent alone also runs the primary action's handlers (measured
      /// here: one `.touchUpInside` opened one line, and that plus a sent primary action opened two), after the actions
      /// added for `.touchUpInside` itself.
      @Test func a_press_on_the_line_begun_on_one_row_opens_nothing_once_the_cell_shows_another() throws {
        let lone = LoneCell()
        defer { lone.close() }
        let (rows, paint) = try twoRowsBlockedByPaint()
        lone.show(rows[0])
        lone.cell.blockedControl.sendActions(for: .touchDown)
        lone.show(rows[1])
        #expect(!lone.cell.blockedControl.isHidden, "the second row draws its line as a button")
        lone.cell.blockedControl.sendActions(for: .touchUpInside)
        #expect(lone.lines.isEmpty, "nothing is opened for a row the cell no longer shows")
        // And the press leaves no owner: the next tap is the row the cell shows, once.
        lone.cell.blockedControl.sendActions(for: .touchDown)
        lone.cell.blockedControl.sendActions(for: .touchUpInside)
        #expect(lone.lines == [paint], "one line for one tap")
      }

      @Test func the_controls_are_quiet_until_placed() throws {
        let fresh = TodoBlockCell(frame: CGRect(x: 0, y: 0, width: 390, height: 80))
        for control in [fresh.repeatControl, fresh.blockedControl] as [UIControl] {
          let name = String(describing: type(of: control))
          #expect(control.isHidden, "\(name) on a fresh cell")
          #expect(!control.isAccessibilityElement, "\(name) on a fresh cell")
          #expect(!control.canBecomeFocused, "\(name) on a fresh cell")
        }

        // A row with a repeat and no line: the repeat's control is placed, the line's stays quiet.
        let lone = LoneCell()
        defer { lone.close() }
        lone.show(try twoRepeatingRows()[0])
        let lineControl = lone.cell.blockedControl
        #expect(!lone.cell.repeatControl.isHidden, "the repeat's control is placed")
        #expect(lineControl.isHidden)
        #expect(!lineControl.isAccessibilityElement)
        #expect(!lineControl.canBecomeFocused)
        #expect(lone.cell.accessibilityElements?.contains { $0 as AnyObject === lineControl } == false)
      }

      /// The repeat's element asks once: refused (actions held) or not, it says it handled the activation, so the
      /// system does not tap the control under it as well.
      @Test(arguments: [true, false])
      func one_activation_of_the_repeat_makes_at_most_one_report(taken: Bool) throws {
        let lone = LoneCell()
        defer { lone.close() }
        lone.takesReports = taken
        lone.show(try twoRepeatingRows()[0])
        #expect(lone.cell.repeatElement.accessibilityLabel == "Repeats every week")
        let handled = lone.cell.repeatElement.accessibilityActivate()
        // What the system does with an activation the element did not handle: a tap at its activation point.
        if !handled { touch(lone.cell.repeatControl) }
        #expect(handled)
        #expect(lone.reported == [.action(.editRepeat)])
      }

      @Test func a_tap_on_the_repeat_control_keeps_the_caret() throws {
        let screen = try bookTheFlights()
        let line = try screen.focus(0)
        let cell = try cell(screen, 0)
        let selected = line.selectedRange
        #expect(selected == NSRange(location: 16, length: 0))
        touch(cell.repeatControl)
        screen.window.layoutIfNeeded()
        #expect(line.isFirstResponder)
        #expect(line.selectedRange == selected)
        #expect(!cell.repeatControl.isFirstResponder)

        let glyph = try #require(try replicaRects(of: cell).repeatMark)
        #expect(cell.hitTest(CGPoint(x: glyph.midX, y: glyph.midY), with: nil) === cell.repeatControl)
        let words = cell.line.convert(cell.line.bounds, to: cell)
        let hit = try #require(cell.hitTest(CGPoint(x: words.midX, y: words.midY), with: nil))
        #expect(hit.isDescendant(of: cell.line), "the words take a touch on them: \(hit)")
      }

      @Test func a_press_does_not_run_the_replica_again() throws {
        let screen = try bookTheFlights()
        let cell = try cell(screen, 0)
        let layouts = cell.replicaLayouts
        let frames = [cell.repeatControl.frame, cell.blockedControl.frame]
        let marks = try #require(drawnMarks(of: cell))
        let attachment = marks.length - "\nBlocked by Buy paint".utf16.count - 1
        let blocked = marks.length - 1
        #expect(marks.attribute(.attachment, at: attachment, effectiveRange: nil) != nil, "the offset is the repeat's")

        cell.repeatControl.isHighlighted = true
        screen.window.layoutIfNeeded()
        #expect(colour(of: drawnMarks(of: cell), at: attachment) == .tertiaryLabel, "the pressed repeat mark")
        #expect(colour(of: drawnMarks(of: cell), at: blocked) == .secondaryLabel)
        #expect(colour(of: drawnMarks(of: cell), at: 0) == .secondaryLabel)
        cell.repeatControl.isHighlighted = false
        screen.window.layoutIfNeeded()
        #expect(colour(of: drawnMarks(of: cell), at: attachment) == .secondaryLabel)

        cell.blockedControl.isHighlighted = true
        screen.window.layoutIfNeeded()
        #expect(colour(of: drawnMarks(of: cell), at: blocked) == .tertiaryLabel, "the pressed line")
        #expect(colour(of: drawnMarks(of: cell), at: attachment) == .secondaryLabel)
        cell.blockedControl.isHighlighted = false
        screen.window.layoutIfNeeded()
        #expect(colour(of: drawnMarks(of: cell), at: blocked) == .secondaryLabel)
        // Drawn as before the press (the symbol's image is made again, so the strings are compared, and the colours).
        #expect(drawnMarks(of: cell)?.string == marks.string)
        for offset in [0, attachment, blocked] {
          #expect(colour(of: drawnMarks(of: cell), at: offset) == colour(of: marks, at: offset), "at \(offset)")
        }

        #expect(cell.replicaLayouts == layouts, "a press and a release run the replica no more")
        #expect([cell.repeatControl.frame, cell.blockedControl.frame] == frames)
      }

      /// The reference row M2 measured: `Read the lease`, weekly, blocked by `Buy paint`, `Plan for today` shown; and
      /// D53's areas as Task 4 recorded them for it at 390 (width by height of the repeat's, then the line's).
      @Test(arguments: [
        (UIContentSizeCategory.large, CGSize(width: 36.50, height: 20.19), CGSize(width: 126.99, height: 31.57)),
        (.accessibilityMedium, nil, CGSize(width: 207.10, height: 29.38)),
        (.accessibilityExtraExtraExtraLarge, nil, CGSize(width: 205.73, height: 104.16)),
      ] as [(UIContentSizeCategory, CGSize?, CGSize)])
      func a_control_never_overlaps_the_words_the_circle_or_plan_for_today(
        category: UIContentSizeCategory, repeatArea: CGSize?, lineArea: CGSize
      ) throws {
        // The blocker's line on a live day page (tomorrow's), so the line is a control (D56); the marks drawn are the
        // same as M2's, whatever page the blocker is on.
        let blocker = try makePage(
          [row("e-paint", "k-paint", "Buy paint", planDate: nil)], id: "day:2026-11-27", date: "2026-11-27",
          type: "daily")
        let screen = try Screen.editing(
          [row("plan", "k-plan", "Read the lease", role: "reference", planDate: nil)],
          tasks: [todo("k-plan"), todo("k-paint", title: "Buy paint")], height: 3000, category: category,
          today: today, pages: [blocker],
          rest: [
            ("todoRepeats", .array([weekly("k-plan")])), ("links", .array([link(blocked: "k-plan", blocker: "k-paint")])),
          ])
        let cell = try cell(screen, 0)
        #expect(!cell.planButton.isHidden, "the row shows Plan for today")
        #expect(drawnMarks(of: cell)?.string == "\u{FFFC}\nBlocked by Buy paint")
        let band = band(of: cell)
        #expect(band.planUnder == category.isAccessibilityCategory)
        let words = cell.line.convert(cell.line.bounds, to: cell)
        let others: [(String, CGRect)] = [("the words", words), ("the circle", cell.circle.frame)]
        let plan = cell.planButton.frame
        let elements = [cell.repeatElement, cell.blockedElement]
        for (control, element) in zip([cell.repeatControl as UIControl, cell.blockedControl], elements) {
          let name = element.accessibilityLabel ?? "?"
          #expect(!control.isHidden, "\(name) is shown")
          for frame in [control.frame, frameInCell(element, of: cell)] {
            #expect(!frame.isEmpty, "\(name): \(frame)")
            for (other, rect) in others {
              let overlap = frame.intersection(rect)
              #expect(overlap.isNull || overlap.width <= 0.5 || overlap.height <= 0.5, "\(name) \(frame) over \(other) \(rect)")
            }
            let overPlan = frame.intersection(plan)
            #expect(overPlan.isNull || overPlan.width < 0.01 || overPlan.height < 0.01, "\(name) \(frame) over the plan button \(plan)")
            #expect(frame.minY >= band.top - 0.01 && frame.maxY <= band.bottom + 0.01, "\(name) \(frame) in its band \(band)")
            #expect(cell.bounds.insetBy(dx: -0.01, dy: -0.01).contains(frame), "\(name) \(frame) inside the cell")
          }
        }
        let size = (repeat: cell.repeatControl.frame.size, line: cell.blockedControl.frame.size)
        if let repeatArea {
          #expect(
            abs(size.repeat.width - repeatArea.width) <= 0.5 && abs(size.repeat.height - repeatArea.height) <= 0.5,
            "\(category.rawValue): the repeat's area \(size.repeat), recorded \(repeatArea)")
        }
        #expect(
          abs(size.line.width - lineArea.width) <= 0.5 && abs(size.line.height - lineArea.height) <= 0.5,
          "\(category.rawValue): the line's area \(size.line), recorded \(lineArea)")
      }

      /// A marked reference row at the default size whose `Blocked by` line wraps, `Plan for today` beside the words:
      /// each control and each element in its band, clear of the button, inside the cell (P6).
      @Test func a_wrapped_line_beside_plan_for_today_stays_in_its_band() throws {
        let title = "Buy the paint, the brushes and the tape for the hall"
        let blocker = try makePage(
          [row("e-paint", "k-paint", title, planDate: nil)], id: "day:2026-11-27", date: "2026-11-27", type: "daily")
        let screen = try Screen.editing(
          [row("plan", "k-plan", "Read the lease", role: "reference", planDate: nil)],
          tasks: [todo("k-plan"), todo("k-paint", title: title)], height: 3000, category: .large, today: today,
          pages: [blocker],
          rest: [
            ("todoRepeats", .array([weekly("k-plan")])), ("links", .array([link(blocked: "k-plan", blocker: "k-paint")])),
          ])
        let cell = try cell(screen, 0)
        #expect(!cell.planButton.isHidden, "the row shows Plan for today")
        #expect(drawnMarks(of: cell)?.string == "\u{FFFC}\nBlocked by \(title)")
        let band = band(of: cell)
        #expect(!band.planUnder, "Plan for today beside the words")
        let line = frameInCell(cell.blockedElement, of: cell)
        #expect(line.height > 25, "the line wraps: \(line)")
        let plan = cell.planButton.frame
        let parts: [(String, CGRect)] = [
          ("the repeat's control", cell.repeatControl.frame), ("the repeat", frameInCell(cell.repeatElement, of: cell)),
          ("the line's control", cell.blockedControl.frame), ("the line", line),
        ]
        for (name, frame) in parts {
          #expect(!frame.isEmpty, "\(name): \(frame)")
          #expect(frame.minY >= band.top - 0.01 && frame.maxY <= band.bottom + 0.01, "\(name) \(frame) in its band \(band)")
          let overPlan = frame.intersection(plan)
          #expect(overPlan.isNull || overPlan.width < 0.01 || overPlan.height < 0.01, "\(name) \(frame) over the plan button \(plan)")
          #expect(cell.bounds.insetBy(dx: -0.01, dy: -0.01).contains(frame), "\(name) \(frame) inside the cell \(cell.bounds)")
        }
      }

      @Test func a_row_with_both_splits_the_areas_at_the_midpoint() throws {
        let screen = try bookTheFlights()
        let cell = try cell(screen, 0)
        let rects = try replicaRects(of: cell)
        let split = (try #require(rects.repeatMark).maxY + (try #require(rects.blockedBy)).minY) / 2
        #expect(abs(cell.repeatControl.frame.maxY - split) <= 0.5, "\(cell.repeatControl.frame) against \(split)")
        #expect(abs(cell.blockedControl.frame.minY - split) <= 0.5, "\(cell.blockedControl.frame) against \(split)")
        // The visible parts do not move: each lies within its control where the band allows.
        #expect(cell.repeatControl.frame.insetBy(dx: -0.5, dy: -0.5).contains(try #require(rects.repeatMark)))
        #expect(cell.blockedControl.frame.insetBy(dx: -0.5, dy: -0.5).contains(try #require(rects.blockedBy)))
      }

      @Test func no_row_is_taller_with_a_control() throws {
        let screen = try bookTheFlights()
        let cell = try cell(screen, 0)
        func fitted() -> CGFloat {
          cell.systemLayoutSizeFitting(
            CGSize(width: cell.bounds.width, height: 0), withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
          ).height
        }
        let shown = cell.bounds.height
        let withControls = fitted()
        #expect(!cell.repeatControl.isHidden && !cell.blockedControl.isHidden)
        cell.repeatControl.removeFromSuperview()
        cell.blockedControl.removeFromSuperview()
        cell.setNeedsLayout()
        cell.layoutIfNeeded()
        let without = fitted()
        #expect(abs(withControls - without) <= 0.5, "\(withControls) with the controls, \(without) without")
        #expect(abs(shown - without) <= 0.5, "\(shown) shown, \(without) without the controls")
      }

      /// `Paint the hall` (and the other blocked rows) and their blockers: `Buy paint` on today's page, `Grout` on a
      /// document page only.
      private func blockedRows(blockers: [String], category: UIContentSizeCategory = .large) throws -> Screen {
        try Screen.editing(
          blockedBlocks, tasks: blockedTasks, category: category, today: today, pages: [try groutsPage()],
          rest: [("links", .array(blockers.map { link(blocked: "k-one", blocker: $0) }))])
      }

      private var blockedBlocks: [Block] { [row("one", "k-one", "Paint the hall"), row("paint", "k-paint", "Buy paint")] }
      private var blockedTasks: [JSONValue] {
        [todo("k-one"), todo("k-paint", title: "Buy paint"), todo("k-grout", title: "Grout")]
      }
      private func groutsPage() throws -> Page {
        try makePage([row("grout-row", "k-grout", "Grout", planDate: nil)], id: "doc")
      }

      /// `Paint the hall`'s row as the list would make it, with its facts, read from the same page and workspace.
      private func paintTheHall(blockers: [String]) throws -> (row: BlockRow, facts: RowFacts) {
        let page = try makePage(blockedBlocks, id: "day:\(today)", date: today, type: "daily")
        let workspace = try makeWorkspace(
          pages: [page, try groutsPage()], tasks: blockedTasks,
          rest: [("links", .array(blockers.map { link(blocked: "k-one", blocker: $0) }))])
        let rows = BlockRows.rows(for: page, in: workspace, today: try #require(LocalDate(today)))
        let row = try #require(rows.first { $0.id == "one" })
        guard case .todo(_, _, _, let facts?) = row.kind else { throw RowHasNoFacts() }
        return (row, facts)
      }

      private struct RowHasNoFacts: Error {}

      @Test func one_openable_blocker_is_a_button() throws {
        let screen = try blockedRows(blockers: ["k-paint"])
        var requested: [(String, Blocker.Line)] = []
        screen.controller.onLineRequested = { requested.append(($0, $1)) }
        let cell = try cell(screen, 0)
        #expect(drawnMarks(of: cell)?.string == "Blocked by Buy paint")
        #expect(!cell.blockedControl.isHidden)
        #expect(cell.blockedControl.menu == nil)
        #expect(!cell.blockedControl.showsMenuAsPrimaryAction)
        #expect(cell.blockedElement.accessibilityTraits == .button)
        #expect(cell.blockedElement.accessibilityLabel == "Blocked by Buy paint")
        cell.blockedControl.sendActions(for: .primaryActionTriggered)
        let line = Blocker.Line(pageId: "day:\(today)", blockId: "paint", day: LocalDate(today))
        #expect(requested.map(\.0) == ["one"])
        #expect(requested.map(\.1) == [line])
      }

      @Test func several_are_a_menu_with_an_unopenable_one_disabled() throws {
        let screen = try blockedRows(blockers: ["k-paint", "k-grout"])
        let shown = try cell(screen, 0)
        #expect(drawnMarks(of: shown)?.string == "Blocked by 2")
        #expect(shown.blockedControl.showsMenuAsPrimaryAction)
        let (row, read) = try paintTheHall(blockers: ["k-paint", "k-grout"])
        #expect(read.blockers.map(\.words) == ["Buy paint", "Grout"])
        #expect(read.blockers.last?.line == Blocker.Line(pageId: "doc", blockId: "grout-row", day: nil))
        // A third blocker with no line: no workspace gives one (a link is in force only while its blocker has a live
        // row), so the facts are made by hand.
        let facts = RowFacts(
          marks: read.marks, blockedBy: "Blocked by 3", planForToday: false, menu: read.menu,
          repeatName: read.repeatName, repeatLabel: read.repeatLabel, blockedByLabel: "Blocked by 3…",
          blockers: read.blockers + [Blocker(taskId: "k-tiles", words: "Tiles", line: nil)])
        let lone = LoneCell()
        defer { lone.close() }
        lone.show(row, facts: facts)
        let cell = lone.cell
        #expect(!cell.blockedControl.isHidden)
        #expect(cell.blockedControl.showsMenuAsPrimaryAction)
        let items = (cell.blockedControl.menu?.children ?? []).compactMap { $0 as? UIAction }
        #expect(items.map(\.title) == ["Buy paint", "Grout", "Tiles"])
        // D56, as on the Tasks row (`Blocker.opens`): only a line on a live day page opens.
        #expect(items.map { $0.attributes.contains(.disabled) } == [false, true, true])
        #expect(cell.blockedElement.accessibilityTraits == .button)
        #expect(cell.blockedElement.accessibilityRespondsToUserInteraction)
        #expect(cell.blockedElement.accessibilityLabel == "Blocked by 3")

        for item in items { item.performWithSender(nil, target: nil) }
        #expect(lone.lines == [Blocker.Line(pageId: "day:\(today)", blockId: "paint", day: LocalDate(today))])
      }

      @Test func a_menu_disables_the_item_whose_line_is_on_a_document_page() throws {
        let screen = try blockedRows(blockers: ["k-grout", "k-paint"])
        var requested: [Blocker.Line] = []
        screen.controller.onLineRequested = { requested.append($1) }
        let cell = try cell(screen, 0)
        #expect(drawnMarks(of: cell)?.string == "Blocked by 2")
        #expect(!cell.blockedControl.isHidden)
        #expect(cell.blockedControl.showsMenuAsPrimaryAction)
        #expect(cell.blockedElement.accessibilityTraits == .button)
        let items = (cell.blockedControl.menu?.children ?? []).compactMap { $0 as? UIAction }
        #expect(items.map(\.title) == ["Grout", "Buy paint"], "in link order")
        #expect(items.map { $0.attributes.contains(.disabled) } == [true, false])
        for item in items { item.performWithSender(nil, target: nil) }
        #expect(requested == [Blocker.Line(pageId: "day:\(today)", blockId: "paint", day: LocalDate(today))])
      }

      @Test func one_blocker_on_a_document_page_is_words() throws {
        let screen = try blockedRows(blockers: ["k-grout"])
        var requested: [Blocker.Line] = []
        screen.controller.onLineRequested = { requested.append($1) }
        let line = try screen.focus(0)
        let cell = try cell(screen, 0)
        #expect(drawnMarks(of: cell)?.string == "Blocked by Grout")
        #expect(cell.blockedControl.isHidden)
        #expect(!cell.blockedControl.isAccessibilityElement)
        #expect(cell.blockedElement.accessibilityTraits == .staticText)
        #expect(!cell.blockedElement.accessibilityTraits.contains(.button))
        #expect(!cell.blockedElement.accessibilityRespondsToUserInteraction)
        #expect(cell.blockedElement.accessibilityLabel == "Blocked by Grout")
        #expect(!cell.blockedElement.accessibilityActivate(), "VoiceOver's activation is not taken")
        cell.blockedControl.sendActions(for: .primaryActionTriggered)
        #expect(requested.isEmpty)

        // A tap on the words `Blocked by Grout` is a tap on the marks: the caret goes in the words, at their end.
        let drawn = try #require(try replicaRects(of: cell).blockedBy)
        let onLine = CGPoint(x: drawn.midX, y: drawn.midY)
        #expect(cell.hitTest(onLine, with: nil) === cell.line)
        let position = try #require(line.closestPosition(to: cell.convert(onLine, to: line)))
        #expect(line.offset(from: line.beginningOfDocument, to: position) == ("Paint the hall" as NSString).length)
      }

      @Test func one_unopenable_blocker_is_words() throws {
        let (row, read) = try paintTheHall(blockers: ["k-paint"])
        let facts = RowFacts(
          marks: read.marks, blockedBy: "Blocked by Tiles", planForToday: false, menu: read.menu,
          repeatName: read.repeatName, repeatLabel: read.repeatLabel, blockedByLabel: read.blockedByLabel,
          blockers: [Blocker(taskId: "k-tiles", words: "Tiles", line: nil)])
        let lone = LoneCell()
        defer { lone.close() }
        lone.show(row, facts: facts)
        #expect(lone.cell.blockedControl.isHidden)
        #expect(lone.cell.blockedElement.accessibilityTraits == .staticText)
        #expect(lone.cell.blockedElement.accessibilityLabel == "Blocked by Tiles")
        #expect(lone.cell.accessibilityElements?.contains { $0 as AnyObject === lone.cell.blockedElement } == true)
        lone.cell.blockedControl.sendActions(for: .primaryActionTriggered)
        #expect(lone.lines.isEmpty)
      }

      /// The menu's element leaves its activation to the system, which taps at the element's activation point: it lies
      /// on the line's control, in both forms, at the default and the largest size.
      @Test(arguments: [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
      func voiceovers_activation_of_the_line_lands_on_its_control(category: UIContentSizeCategory) throws {
        for (blockers, label) in [(["k-paint"], "Blocked by Buy paint"), (["k-paint", "k-grout"], "Blocked by 2")] {
          // `Grout`'s line is on a document page: in the menu, disabled, the menu still a control.
          let screen = try blockedRows(blockers: blockers, category: category)
          let shown = try cell(screen, 0)
          #expect(shown.blockedElement.accessibilityLabel == label)
          #expect(!shown.blockedControl.isHidden, "\(label)")
          let point = shown.blockedElement.accessibilityActivationPoint
          // In the cell's space through the screen's offset of the cell's origin (`frameInCell`'s way).
          let origin = UIAccessibility.convertToScreenCoordinates(CGRect(x: 0, y: 0, width: 1, height: 1), in: shown)
          let inCell = CGPoint(x: point.x - origin.minX, y: point.y - origin.minY)
          let control = shown.blockedControl.frame
          #expect(control.contains(inCell), "\(label): \(inCell) outside the control \(control)")
          #expect(shown.hitTest(inCell, with: nil) === shown.blockedControl, "\(label): a tap at \(inCell) reaches it")
        }
      }

      @Test func the_line_reports_its_line_while_actions_are_held() throws {
        let screen = try blockedRows(blockers: ["k-paint"])
        var requested: [String] = []
        screen.controller.onLineRequested = { id, _ in requested.append(id) }
        screen.controller.actingRow = "other"
        screen.window.layoutIfNeeded()
        try cell(screen, 0).blockedControl.sendActions(for: .primaryActionTriggered)
        #expect(requested == ["one"], "while another row's action is out")
        screen.controller.actingRow = nil
        screen.controller.pausesRowActions = true
        screen.window.layoutIfNeeded()
        try cell(screen, 0).blockedControl.sendActions(for: .primaryActionTriggered)
        #expect(requested == ["one", "one"], "while row actions are paused")
      }

      @Test func a_done_or_cancelled_row_draws_no_line_and_no_control() throws {
        let screen = try Screen.editing(
          [row("done", "k-done", "Pay the rent"), row("cx", "k-cx", "Send the form"), row("paint", "k-paint", "Buy paint")],
          tasks: [todo("k-done", status: "done"), todo("k-cx", status: "cancelled"), todo("k-paint", title: "Buy paint")],
          today: today,
          rest: [
            ("todoRepeats", .array([weekly("k-done"), weekly("k-cx")])),
            (
              "links",
              .array([link(blocked: "k-done", blocker: "k-paint"), link(blocked: "k-cx", blocker: "k-paint")])
            ),
          ])
        #expect(try marks(screen, 0) == nil)
        #expect(try marks(screen, 1)?.string == "Cancelled")
        for item in 0..<2 {
          let cell = try cell(screen, item)
          #expect(cell.repeatControl.isHidden, "row \(item)")
          #expect(cell.blockedControl.isHidden, "row \(item)")
          let elements = cell.accessibilityElements ?? []
          #expect(!elements.contains { $0 as AnyObject === cell.repeatElement }, "row \(item)")
          #expect(!elements.contains { $0 as AnyObject === cell.blockedElement }, "row \(item)")
        }
      }

      @Test func the_elements_are_circle_words_marks_repeat_line_plan() throws {
        // A reference row has no Since (a plan row's for today alone): its date tag, the repeat, the line, the button.
        let screen = try Screen.editing(
          [row("ref", "k-ref", "Read the lease", role: "reference", planDate: nil), row("paint", "k-paint", "Buy paint")],
          tasks: [todo("k-ref", deadlineOn: "2026-11-27"), todo("k-paint", title: "Buy paint")], today: today,
          rest: [
            ("todoRepeats", .array([weekly("k-ref")])), ("links", .array([link(blocked: "k-ref", blocker: "k-paint")])),
          ])
        let cell = try cell(screen, 0)
        #expect(drawnMarks(of: cell)?.string == "Due tomorrow · \u{FFFC}\nBlocked by Buy paint")
        let elements = (cell.accessibilityElements ?? []).map { $0 as AnyObject }
        #expect(elements.count == 6)
        let expected: [AnyObject] = [
          cell.circle, cell.line, try #require(elements.dropFirst(2).first), cell.repeatElement, cell.blockedElement,
          cell.planButton,
        ]
        #expect(zip(elements, expected).allSatisfy { $0 === $1 }, "\(elements)")
        let marks = try #require(elements.dropFirst(2).first as? UIAccessibilityElement)
        #expect(marks.accessibilityLabel == "Due tomorrow")
        // The views' own frames; the marks' elements' frames as VoiceOver reads them, on the screen.
        for view in [cell.circle, cell.line, cell.planButton] as [UIView] {
          #expect(!view.convert(view.bounds, to: nil).isEmpty, "\(view) has a frame")
        }
        for element in [marks, cell.repeatElement, cell.blockedElement] {
          #expect(!element.accessibilityFrame.isEmpty, "\(element.accessibilityLabel ?? "?") has a frame on the screen")
        }
      }

      @Test func the_marks_element_says_no_repeat_and_no_blocked_by() throws {
        let screen = try bookTheFlights()
        let cell = try cell(screen, 0)
        let marks = try #require((cell.accessibilityElements ?? []).dropFirst(2).first as? UIAccessibilityElement)
        #expect(marks.accessibilityLabel == "Due tomorrow, Since Nov 3")
        #expect(cell.repeatElement.accessibilityLabel == "Repeats every week")
        #expect(cell.repeatElement.accessibilityTraits == .button)
        #expect(cell.repeatElement.accessibilityHint == nil)
        #expect(cell.blockedElement.accessibilityLabel == "Blocked by Buy paint")

        // A row whose repeat and line are all it has: no marks element.
        let bare = try Screen.editing(
          [row("rep", "k-rep", "Water the plants"), row("paint", "k-paint", "Buy paint")],
          tasks: [todo("k-rep"), todo("k-paint", title: "Buy paint")], today: today,
          rest: [
            ("todoRepeats", .array([weekly("k-rep")])), ("links", .array([link(blocked: "k-rep", blocker: "k-paint")])),
          ])
        let only = try self.cell(bare, 0)
        #expect(drawnMarks(of: only)?.string == "\u{FFFC}\nBlocked by Buy paint")
        let elements = (only.accessibilityElements ?? []).map { $0 as AnyObject }
        let expected: [AnyObject] = [only.circle, only.line, only.repeatElement, only.blockedElement]
        #expect(elements.count == expected.count && zip(elements, expected).allSatisfy { $0 === $1 }, "\(elements)")
      }

      @Test func a_keystroke_that_keeps_the_marks_does_not_move_the_controls() throws {
        let screen = try bookTheFlights()
        let line = try screen.focus(0)
        let cell = try cell(screen, 0)
        let frames = [cell.repeatControl.frame, cell.blockedControl.frame]
        let layouts = cell.replicaLayouts
        let snapshots = screen.controller.appliedSnapshots
        for character in " now" { line.insertText(String(character)) }
        screen.window.layoutIfNeeded()
        #expect(try screen.words()[0] == "Book the flights now")
        #expect(screen.controller.appliedSnapshots == snapshots, "no snapshot is applied for a keystroke")
        #expect(try screen.cell(0) === cell)
        #expect([cell.repeatControl.frame, cell.blockedControl.frame] == frames)
        #expect(cell.replicaLayouts == layouts, "the replica is not run for a keystroke")
        #expect(line.isFirstResponder)
      }

      /// Measured on iOS 26.5: a size change (`.large` to `.accessibilityMedium` through the window's trait override)
      /// keeps the cell and its content view's secondary guide (the same object): the frames' key (the size) is what
      /// runs the replica again there. The marks going and coming back give the content view another guide each time
      /// (never nil): the controls are hidden, then follow the new guide, which is laid out again for its identity
      /// alone (the marks, the size and the width are those the kept rects were made for).
      @Test func a_new_secondary_guide_is_taken_by_identity() throws {
        let screen = try bookTheFlights()
        let cell = try cell(screen, 0)
        let small = (repeat: cell.repeatElement.accessibilityFrame, line: cell.blockedElement.accessibilityFrame)
        let layouts = cell.replicaLayouts

        screen.window.traitOverrides.preferredContentSizeCategory = .accessibilityMedium
        screen.window.layoutIfNeeded()
        screen.list.layoutIfNeeded()
        let grown = try self.cell(screen, 0)
        let after = try #require((grown.contentView as? UIListContentView)?.secondaryTextLayoutGuide)
        #expect(grown !== cell || grown.replicaLayouts > layouts, "the size ran the replica again")
        // The controls follow the label as laid out now.
        let rects = try replicaRects(of: grown)
        #expect(close(frameInCell(grown.repeatElement, of: grown), try #require(rects.repeatMark)))
        #expect(close(frameInCell(grown.blockedElement, of: grown), try #require(rects.blockedBy)))
        #expect(grown.repeatControl.frame.insetBy(dx: -0.5, dy: -0.5).contains(try #require(rects.repeatMark)))
        #expect(grown.blockedControl.frame.insetBy(dx: -0.5, dy: -0.5).contains(try #require(rects.blockedBy)))
        #expect(grown.repeatElement.accessibilityFrame != small.repeat, "the repeat's element moved with the size")
        #expect(grown.blockedElement.accessibilityFrame != small.line)

        // The marks gone: both controls hidden.
        let plain = try makePage(
          [row("all", "k-all", "Book the flights"), row("paint", "k-paint", "Buy paint")], id: "day:\(today)",
          date: today, type: "daily")
        screen.controller.replace(
          document: plain.document,
          in: try makeWorkspace(pages: [plain], tasks: [todo("k-all"), todo("k-paint", title: "Buy paint")]))
        screen.window.layoutIfNeeded()
        let bare = try self.cell(screen, 0)
        #expect((bare.contentConfiguration as? UIListContentConfiguration)?.secondaryAttributedText == nil)
        #expect(bare.repeatControl.isHidden)
        #expect(bare.blockedControl.isHidden)
        let bareLayouts = bare.replicaLayouts

        // The marks back, at the same size: the controls lie on the guide the content view has now.
        let marked = try makePage(
          [row("all", "k-all", "Book the flights"), row("paint", "k-paint", "Buy paint")], id: "day:\(today)",
          date: today, type: "daily")
        screen.controller.replace(
          document: marked.document,
          in: try makeWorkspace(
            pages: [marked, try draft(carrying: ["k-all"])],
            tasks: [todo("k-all", deadlineOn: "2026-11-27", createdOn: "2026-11-03"), todo("k-paint", title: "Buy paint")],
            rest: [
              ("todoRepeats", .array([weekly("k-all")])), ("links", .array([link(blocked: "k-all", blocker: "k-paint")])),
            ]))
        screen.window.layoutIfNeeded()
        let back = try self.cell(screen, 0)
        let guide = try #require((back.contentView as? UIListContentView)?.secondaryTextLayoutGuide)
        #expect(back === bare, "the same cell draws the row throughout")
        #expect(guide !== after, "the marks back come with another guide")
        #expect(back.replicaLayouts == bareLayouts + 1, "the new guide alone runs the replica again")
        #expect(!back.repeatControl.isHidden && !back.blockedControl.isHidden)
        let again = try replicaRects(of: back)
        #expect(close(frameInCell(back.repeatElement, of: back), try #require(again.repeatMark)))
        #expect(back.blockedControl.frame.insetBy(dx: -0.5, dy: -0.5).contains(try #require(again.blockedBy)))
      }
    }
  }
#endif
