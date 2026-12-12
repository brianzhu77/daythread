#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// The day the tests' page is of, and the app's today: a Thursday, never the device's.
  private let thursday = "2026-11-26"

  /// `p` an empty paragraph, `w` `Call`.
  private func accessPage() -> [Block] {
    [block("p", "paragraph", text: nil), block("w", "paragraph", text: "Call")]
  }

  /// The rows a line takes in the list, in order.
  private enum Row: Int {
    case p, w
  }

  private let fourDays = ["Thu, Nov 26", "Fri, Nov 27", "Sat, Nov 28", "Sun, Nov 29"]

  extension OnScreen {
    /// The `@` list for VoiceOver, at the text sizes and in a wide window (§19.5, Rulings 4, 5, 9 and 15, R18).
    @MainActor
    @Suite struct DateListAccessTests {
      /// A day page of `thursday`, today `thursday`, the event ids `e1`, `e2`, … in turn.
      private func editing(
        width: CGFloat = 390, height: CGFloat = 844, category: UIContentSizeCategory = .large
      ) throws -> Screen {
        let screen = try Screen.editing(
          accessPage(), width: width, height: height, category: category, today: thursday)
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

      private func panel(_ screen: Screen) throws -> CaretList {
        try #require(screen.controller.caretList)
      }

      private func actionNames(_ line: LineTextView) -> [String] {
        line.accessibilityCustomActions?.map(\.name) ?? []
      }

      // MARK: the announcement (Ruling 9)

      @Test func opening_says_four_choices() throws {
        let screen = try editing()
        var spoken: [String] = []
        screen.controller.announce = { spoken.append($0) }
        let typedIn = try screen.focus(Row.p.rawValue)

        typedIn.insertText("@")
        #expect(spoken == ["4 choices"])

        type("tomorrow", in: typedIn)
        #expect(try panel(screen).rows.map(\.title) == ["Fri, Nov 27"], "the query read")
        #expect(spoken == ["4 choices"], "nothing is said as the query changes")
      }

      @Test func opening_on_the_hint_says_its_words() throws {
        let screen = try editing()
        var spoken: [String] = []
        screen.controller.announce = { spoken.append($0) }
        let typedIn = try screen.focus(Row.p.rawValue)

        typedIn.setMarkedText("@12月", selectedRange: NSRange(location: 4, length: 0))
        #expect(screen.controller.dateList == nil, "nothing opens while text is marked")
        typedIn.unmarkText()

        #expect(screen.controller.dateList?.items == [.hint], "reopened over 12月")
        #expect(spoken == ["Keep typing a date"])
      }

      // MARK: the rows (Rulings 4 and 6)

      @Test func each_row_reads_its_title_and_the_hint_is_static_text() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("@")
        let shown = try panel(screen)
        #expect(try shown.rows.indices.map { try rowCell(shown, $0).accessibilityLabel } == fourDays)
        for index in shown.rows.indices {
          let traits = try rowCell(shown, index).accessibilityTraits
          let expected: UIAccessibilityTraits = index == 0 ? [.button, .selected] : .button
          #expect(traits == expected, "\(fourDays[index]): \(traits.rawValue)")
        }

        type("Nov", in: typedIn)
        #expect(screen.controller.dateList?.items == [.hint])
        let hint = try rowCell(shown, 0)
        #expect(hint.accessibilityLabel == "Keep typing a date")
        #expect(hint.accessibilityValue == "Nov 20 · Fri · 3pm")
        #expect(hint.accessibilityTraits == .staticText, "traits \(hint.accessibilityTraits.rawValue)")
      }

      // MARK: the line's custom actions (R18, Ruling 15)

      @Test func the_line_offers_each_date_as_an_action() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        let own = actionNames(typedIn)
        typedIn.insertText("@")
        #expect(actionNames(typedIn) == fourDays + own)

        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        let saturday = try #require(typedIn.accessibilityCustomActions?.first { $0.name == "Sat, Nov 28" })
        #expect(saturday.actionHandler?(saturday) == true)

        let stored = try #require(try screen.blocks().first { $0.id == "p" }?.content)
        #expect(
          JSON.write(stored)
            == #"[{"type":"dateMention","props":{"eventId":"e1","date":"2026-11-28","time":""}},"#
            + #"{"type":"text","text":" ","styles":{}}]"#)
        #expect(screen.controller.dateList == nil)
        #expect(reports == 1)

        // On the hint alone the list adds none.
        let next = try screen.focus(Row.w.rawValue)
        let nextOwn = actionNames(next)
        type(" @Nov", in: next)
        #expect(screen.controller.dateList?.items == [.hint])
        #expect(actionNames(next) == nextOwn)
      }

      @Test func the_actions_are_made_once_per_rows() throws {
        let screen = try editing()
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("@")
        let first = try #require(typedIn.accessibilityCustomActions)
        let again = try #require(typedIn.accessibilityCustomActions)
        #expect(first.prefix(4).map(\.name) == fourDays, "the four days' actions, compared below")
        #expect(first.count == again.count)
        #expect(zip(first, again).allSatisfy { $0 === $1 }, "the same rows, the same actions")

        // `@t` lists only the hint, which offers none: `tod` lists another row.
        type("tod", in: typedIn)
        #expect(try panel(screen).rows.map(\.title) == ["Thu, Nov 26"])
        let other = try #require(typedIn.accessibilityCustomActions?.first)
        #expect(other.name == "Thu, Nov 26")
        #expect(first.allSatisfy { $0 !== other }, "other rows, new actions")
        #expect(typedIn.accessibilityCustomActions?.first === other)

        // The same for `/`.
        try screen.press(typedIn, UIKeyCommand.inputEscape)
        let slashLine = try screen.focus(Row.w.rawValue)
        type(" /", in: slashLine)
        let slashFirst = try #require(slashLine.accessibilityCustomActions)
        #expect(slashFirst.first?.name == "Task")
        let slashAgain = try #require(slashLine.accessibilityCustomActions)
        #expect(slashFirst.count == slashAgain.count)
        #expect(zip(slashFirst, slashAgain).allSatisfy { $0 === $1 })
        slashLine.insertText("t")
        let filtered = try #require(slashLine.accessibilityCustomActions)
        #expect(!filtered.isEmpty)
        #expect(
          filtered.allSatisfy { action in slashFirst.allSatisfy { $0 !== action } }, "other rows, new actions")
      }

      /// Guard: Task 4 posts nothing; no screen or layout change moves VoiceOver to the panel.
      @Test func the_line_keeps_voiceover_s_focus() throws {
        let screen = try editing()
        var posted: [(UIAccessibility.Notification, Any?)] = []
        screen.controller.postsAccessibilityNotification = { posted.append(($0, $1)) }
        let typedIn = try screen.focus(Row.p.rawValue)

        typedIn.insertText("@")
        let shown = try panel(screen)
        try screen.press(typedIn, UIKeyCommand.inputDownArrow)
        type("tomorrow", in: typedIn)
        _ = screen.list

        let moved = posted.filter { notification, argument in
          guard notification == .screenChanged || notification == .layoutChanged else { return false }
          guard let view = argument as? UIView else { return argument == nil && notification == .screenChanged }
          return view === screen.list || view === shown || view.isDescendant(of: shown)
        }
        #expect(moved.isEmpty, "posted with the host or its list: \(moved.map(\.0))")
        #expect(typedIn.isFirstResponder)
      }

      // MARK: the badge (Ruling 5, Correction 10)

      @Test func at_regular_width_the_rows_carry_their_badge() throws {
        let screen = try editing(width: 1024, height: 768)
        // The size classes are an iPad's at these widths, for the measured heights they key; whether a row shows its
        // badge goes by the width alone (`CaretListPlacement.wideFrom`).
        screen.window.traitOverrides.horizontalSizeClass = .regular
        #expect(screen.wait { screen.list.traitCollection.horizontalSizeClass == .regular })
        let typedIn = try screen.focus(Row.p.rawValue)

        typedIn.insertText("@")
        let shown = try panel(screen)
        let badges = ["Today", "Tomorrow", "in 2 days", "in 3 days"]
        #expect(shown.rows.map(\.secondary) == badges)
        #expect(try shown.rows.indices.map { try rowCell(shown, $0).accessibilityValue } == badges)

        type("tomorrow 3pm", in: typedIn)
        #expect(shown.rows.map(\.title) == ["Fri, Nov 27"])
        #expect(shown.rows.map(\.secondary) == ["3:00 PM"])
        #expect(try rowCell(shown, 0).accessibilityValue == "3:00 PM")

        screen.window.frame = CGRect(x: 0, y: 0, width: 390, height: 768)
        screen.window.traitOverrides.horizontalSizeClass = .compact
        // The width changes with the list open and nothing typed (an iPad turned, a Mac window resized): the rows
        // follow it in the layout that follows.
        #expect(screen.wait { screen.list.bounds.width == 390 })
        #expect(screen.controller.dateList?.query == "tomorrow 3pm")
        #expect(shown.rows.map(\.title) == ["Fri, Nov 27"])
        #expect(shown.rows.map(\.secondary) == [nil], "no badge under 900 points")
        #expect(try rowCell(shown, 0).accessibilityValue == nil)

        screen.window.frame = CGRect(x: 0, y: 0, width: 1024, height: 768)
        screen.window.traitOverrides.horizontalSizeClass = .regular
        #expect(screen.wait { screen.list.bounds.width == 1024 })
        #expect(shown.rows.map(\.secondary) == ["3:00 PM"], "the badge back from 900 points")
        #expect(try rowCell(shown, 0).accessibilityValue == "3:00 PM")
      }

      @Test func the_highlighted_day_stays_across_900_points() throws {
        let screen = try editing(width: 1024, height: 768)
        screen.window.traitOverrides.horizontalSizeClass = .regular
        #expect(screen.wait { screen.list.traitCollection.horizontalSizeClass == .regular })
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("@")
        let shown = try panel(screen)
        try screen.press(typedIn, UIKeyCommand.inputDownArrow)
        try screen.press(typedIn, UIKeyCommand.inputDownArrow)
        #expect(shown.highlighted == 2)
        #expect(shown.rows.map(\.title) == fourDays)

        screen.window.frame = CGRect(x: 0, y: 0, width: 390, height: 768)
        screen.window.traitOverrides.horizontalSizeClass = .compact
        #expect(screen.wait { screen.list.bounds.width == 390 })
        #expect(shown.rows.map(\.secondary) == [nil, nil, nil, nil], "the badges went")
        #expect(shown.highlighted == 2, "Sat, Nov 28 stays highlighted")

        screen.window.frame = CGRect(x: 0, y: 0, width: 1024, height: 768)
        screen.window.traitOverrides.horizontalSizeClass = .regular
        #expect(screen.wait { screen.list.bounds.width == 1024 })
        #expect(shown.rows.map(\.secondary) == ["Today", "Tomorrow", "in 2 days", "in 3 days"])
        #expect(shown.highlighted == 2)
      }

      // MARK: the text sizes

      /// Guard: Task 4 measures each date row as itself and places the panel by 1f.2's caps.
      @Test func at_the_accessibility_sizes_the_date_rows_are_whole() throws {
        let screen = try editing(category: .accessibilityExtraExtraExtraLarge)
        let typedIn = try screen.focus(Row.p.rawValue)
        typedIn.insertText("@")
        let shown = try panel(screen)
        _ = screen.list
        #expect(shown.rows.map(\.title) == fourDays)
        #expect(abs(shown.frame.width - 350) <= 0.5, "min(360, 390 - 40): \(shown.frame.width)")

        for index in shown.rows.indices { try expectNoTitleCut(shown, index) }
        let rowsHeight = try drawnRowsHeight(shown)
        // The room on the side it was placed, in the visible bounds' coordinates.
        let page = screen.list
        let offsetY = page.contentOffset.y
        let visible = shown.frame.offsetBy(dx: 0, dy: -offsetY)
        let lineMid = typedIn.convert(typedIn.bounds, to: page).midY - offsetY
        let bottom = min(page.bounds.height, page.keyboardLayoutGuide.layoutFrame.minY - offsetY)
        let room =
          visible.minY >= lineMid
          ? bottom - 10 - visible.minY : visible.maxY - (page.adjustedContentInset.top + 10)
        #expect(
          shown.frame.height >= min(2.5 * shown.rowHeight, room, rowsHeight) - 0.5,
          "the panel \(shown.frame.height), a row \(shown.rowHeight), the rows \(rowsHeight), the room \(room)")
        #expect(shown.frame.height <= rowsHeight + 0.5, "blank under the rows: \(shown.frame.height) for \(rowsHeight)")
      }
    }
  }
#endif
