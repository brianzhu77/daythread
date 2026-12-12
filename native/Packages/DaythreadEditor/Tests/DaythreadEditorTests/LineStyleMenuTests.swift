#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// Aa's menu (§19.7, D90, D94, Ruling 4): the eight line styles in the web's order, the line's own checked, each
    /// other off where the page would refuse it; an item sets the line's kind through the page.
    @MainActor
    @Suite struct LineStyleMenuTests {
      /// The rows as listed: a bullet, a bullet with a nested bullet, that nested bullet, a to-do.
      enum Row: Int, Sendable { case a, b, c, t }

      /// A bullet `a`, a bullet `b` with `c` nested under it, a to-do `t`.
      private func page() -> [Block] {
        [
          block("a", "bulletListItem", text: "a"),
          block("b", "bulletListItem", text: "b", children: [block("c", "bulletListItem", text: "c")]),
          Block(
            id: "t", type: "task",
            props: [
              "taskId": .string("editor-task:t"), "role": .string("plan"), "planDate": .string("2026-10-22"),
            ],
            content: .array([run("t")])),
        ]
      }

      private func barScreen() throws -> Screen {
        let screen = try Screen.editing(page())
        screen.controller.barPlacement = .accessory
        return screen
      }

      /// Aa's eight items as its menu shows them for the bar's state now.
      private func styleItems(_ screen: Screen) throws -> [UIAction] {
        let state = try #require(screen.controller.barState, "the bar has no state")
        let shownMenu = screen.controller.formattingBar.lineStyleMenu(for: state)
        let actions = shownMenu.children.compactMap { $0 as? UIAction }
        #expect(actions.count == shownMenu.children.count, "an item of Aa's menu is not an action")
        return actions
      }

      private func item(_ title: String, in screen: Screen) throws -> UIAction {
        try #require(try styleItems(screen).first { $0.title == title }, "no item \(title)")
      }

      private static let titles = [
        "Body", "Heading 1", "Heading 2", "Heading 3", "Bullet", "Numbered", "To-do", "Quote",
      ]

      @Test func aa_lists_the_eight_styles_with_the_line_s_checked() throws {
        let screen = try barScreen()
        try screen.focus(Row.a.rawValue)

        let shown = try styleItems(screen)

        #expect(shown.map(\.title) == Self.titles)
        #expect(shown.filter { $0.state == .on }.map(\.title) == ["Bullet"])
        #expect(shown.filter { $0.state != .on }.allSatisfy { $0.state == .off })
        #expect(shown.allSatisfy { !$0.attributes.contains(.disabled) }, "a style off on a lone top-level bullet")
        #expect(screen.controller.formattingBar.lineStyleItem.isEnabled, "Aa off on a bullet")
        // The real menu asks for its items when it opens, so they are never read per keystroke.
        let opened = try #require(screen.controller.formattingBar.lineStyleItem.menu, "Aa has no menu")
        #expect(opened.children.count == 1 && opened.children.first is UIDeferredMenuElement)
      }

      @Test func aa_turns_a_line_into_a_heading() throws {
        let screen = try barScreen()
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        try screen.focus(Row.a.rawValue)

        try item("Heading 2", in: screen).performWithSender(nil, target: nil)

        let made = try #require(try screen.blocks().first { $0.id == "a" })
        #expect(made.type == "heading" && made.props["level"]?.intValue == 2)
        #expect(InlineContent(made.content).plain == "a")
        #expect(reports == 1)
        let caretIn = try #require(screen.controller.focusedLine, "the keyboard went")
        #expect(caretIn.rowID == "a" && caretIn.isFirstResponder)
        #expect(try styleItems(screen).filter { $0.state == .on }.map(\.title) == ["Heading 2"])
      }

      /// D94: a heading only at the top level with nothing nested under it.
      @Test(arguments: [Row.b, Row.c])
      func aa_refuses_a_heading_where_it_cannot_stand(_ row: Row) throws {
        let screen = try barScreen()
        try screen.focus(row.rawValue)

        let shown = try styleItems(screen)

        let off = shown.filter { $0.attributes.contains(.disabled) }.map(\.title)
        #expect(off == ["Heading 1", "Heading 2", "Heading 3"])
        #expect(shown.filter { $0.state == .on }.map(\.title) == ["Bullet"])
      }

      /// D90: a to-do takes no other kind; its own item stays on and checked (Ruling 4).
      @Test func aa_on_a_to_do_shows_only_to_do() throws {
        let screen = try barScreen()
        try screen.focus(Row.t.rawValue)

        let shown = try styleItems(screen)

        #expect(shown.filter { $0.state == .on }.map(\.title) == ["To-do"])
        #expect(shown.filter { !$0.attributes.contains(.disabled) }.map(\.title) == ["To-do"])
        #expect(screen.controller.formattingBar.lineStyleItem.isEnabled, "Aa off on a to-do")
      }

      /// Ruling 4: the checked item is on and does nothing.
      @Test func the_checked_style_does_nothing() throws {
        let screen = try barScreen()
        try screen.focus(Row.a.rawValue)
        let before = try #require(screen.controller.document)
        var reports = 0
        screen.controller.onChange = { _, _ in reports += 1 }

        try item("Bullet", in: screen).performWithSender(nil, target: nil)

        #expect(screen.controller.document?.utf8.elementsEqual(before.utf8) == true)
        #expect(reports == 0)
        #expect(screen.controller.focusedLine?.rowID == "a")
      }

      /// Ruling 4: a line with no style (`lineStyle(of:)` nil) shows Aa off, and its menu checks nothing.
      @Test func aa_is_off_on_a_line_with_no_style() throws {
        let screen = try barScreen()
        try screen.focus(Row.a.rawValue)
        let shownBar = screen.controller.formattingBar
        #expect(shownBar.lineStyleItem.isEnabled, "Aa off on a bullet")
        let styled = try #require(screen.controller.barState)
        var unstyled = styled
        unstyled.style = nil
        unstyled.canInsert = false

        shownBar.show(unstyled)

        #expect(!shownBar.lineStyleItem.isEnabled, "Aa on with no style")
        #expect(shownBar.lineStyleMenu(for: unstyled).children.compactMap { ($0 as? UIAction)?.state }.allSatisfy {
          $0 == .off
        })
        shownBar.show(styled)
        #expect(shownBar.lineStyleItem.isEnabled, "Aa still off with the bullet's state shown again")
      }
    }
  }
#endif
