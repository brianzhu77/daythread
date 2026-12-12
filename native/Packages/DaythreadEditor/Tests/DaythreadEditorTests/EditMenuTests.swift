#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// The edit menu over a selection gains Strike and Code beside the system's Bold, Italic and Underline (§19.7,
    /// Ruling 14), through the text view delegate's `textView(_:editMenuForTextIn:suggestedActions:)` (Correction 1).
    @MainActor
    @Suite struct EditMenuTests {
      private static let writingDirection = UIMenu.Identifier("com.apple.menu.writing-direction")

      private func command(_ title: String, _ action: Selector) -> UICommand {
        UICommand(title: title, action: action)
      }

      /// The system's menu as Task 5's probe printed it over a double-tapped word on the iPhone (iOS 26.5), cut to its
      /// shape: inline groups, then `Format` (`com.apple.menu.format`) holding the inline `Text Style` group
      /// (`com.apple.menu.text-style`: Bold, Italic, Underline), `Writing Direction` and `More…`, then more groups.
      private func systemMenu() -> [UIMenuElement] {
        [
          UIMenu(
            identifier: .standardEdit, options: .displayInline,
            children: [
              command("Cut", #selector(UIResponderStandardEditActions.cut(_:))),
              command("Copy", #selector(UIResponderStandardEditActions.copy(_:))),
            ]),
          UIMenu(
            title: "Format", identifier: .format,
            children: [
              UIMenu(
                identifier: .textStyle, options: .displayInline,
                children: [
                  command("Bold", #selector(UIResponderStandardEditActions.toggleBoldface(_:))),
                  command("Italic", #selector(UIResponderStandardEditActions.toggleItalics(_:))),
                  command("Underline", #selector(UIResponderStandardEditActions.toggleUnderline(_:))),
                ]),
              UIMenu(
                title: "Writing Direction", identifier: Self.writingDirection, options: .displayInline,
                children: [
                  command(
                    "Right to Left",
                    #selector(UIResponderStandardEditActions.makeTextWritingDirectionRightToLeft(_:))),
                ]),
            ]),
          UIMenu(
            identifier: UIMenu.Identifier("com.apple.menu.lookup"), options: .displayInline,
            children: [command("Select All", #selector(UIResponderStandardEditActions.selectAll(_:)))]),
        ]
      }

      private func titles(_ elements: [UIMenuElement]) -> [String] { elements.map(\.title) }

      private func submenu(_ identifier: UIMenu.Identifier, in elements: [UIMenuElement]) -> UIMenu? {
        for element in elements {
          guard let found = element as? UIMenu else { continue }
          if found.identifier == identifier { return found }
          if let inner = submenu(identifier, in: found.children) { return inner }
        }
        return nil
      }

      private func editMenu(_ line: LineTextView, suggested: [UIMenuElement]) -> UIMenu? {
        line.delegate?.textView?(line, editMenuForTextIn: line.selectedRange, suggestedActions: suggested)
      }

      @Test func the_edit_menu_gains_strike_and_code_over_a_selection() throws {
        let screen = try Screen.editing([block("p", "paragraph", text: "plain words")])
        let typedIn = try screen.focus(0)
        typedIn.selectedRange = NSRange(location: 0, length: 5)

        let shown = try #require(editMenu(typedIn, suggested: systemMenu()), "the system's menu kept as it was")

        // Everything the system offered is kept, in its order; only the text styles gain two.
        #expect(titles(shown.children) == titles(systemMenu()))
        let styles = try #require(submenu(.textStyle, in: shown.children))
        #expect(titles(styles.children) == ["Bold", "Italic", "Underline", "Strike", "Code"])
        let direction = try #require(submenu(Self.writingDirection, in: shown.children))
        #expect(titles(direction.children) == ["Right to Left"])

        let strike = try #require(styles.children.first { $0.title == "Strike" } as? UIMenuLeaf)
        strike.performWithSender(nil, target: nil)
        let words = try #require(try screen.blocks().first)
        #expect(InlineContent(words.content).json == .array([run("plain", ["strike": .bool(true)]), run(" words")]))

        let code = try #require(styles.children.first { $0.title == "Code" } as? UIMenuLeaf)
        code.performWithSender(nil, target: nil)
        let coded = try #require(try screen.blocks().first)
        #expect(InlineContent(coded.content).json == .array([run("plain", ["code": .bool(true)]), run(" words")]))
      }

      /// Where the system offers no text styles (a shape the probe did not see), the five go in one group at the end.
      @Test func without_the_system_s_styles_the_five_go_at_the_end() throws {
        let screen = try Screen.editing([block("p", "paragraph", text: "plain words")])
        let typedIn = try screen.focus(0)
        typedIn.selectedRange = NSRange(location: 0, length: 5)
        let plain: [UIMenuElement] = [command("Copy", #selector(UIResponderStandardEditActions.copy(_:)))]

        let shown = try #require(editMenu(typedIn, suggested: plain))

        #expect(titles(shown.children).first == "Copy")
        let added = try #require(shown.children.last as? UIMenu)
        #expect(added.options.contains(.displayInline))
        #expect(titles(added.children) == ["Bold", "Italic", "Underline", "Strike", "Code"])
      }

      @Test func nothing_is_added_at_an_empty_caret() throws {
        let screen = try Screen.editing([block("p", "paragraph", text: "plain words")])
        let typedIn = try screen.focus(0, at: 3)

        #expect(editMenu(typedIn, suggested: systemMenu()) == nil, "the system's own menu, as it was")

        // Nor while he composes (Ruling 14: nothing marked).
        typedIn.selectedRange = NSRange(location: 0, length: 5)
        typedIn.setMarkedText("ni", selectedRange: NSRange(location: 0, length: 2))
        #expect(editMenu(typedIn, suggested: systemMenu()) == nil)
      }
    }
  }
#endif
