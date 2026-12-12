#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// The Mac's Format menu (§19.7, Ruling 13): its children replaced by two inline groups, the eight line styles
    /// then the five text styles, each item calling the line's own actions (Ruling 15) and carrying its key where the
    /// Mac keeps it (`StyleKeys`, measured in Task 5).
    @MainActor
    @Suite struct FormatMenuTests {
      private func group(_ index: Int) throws -> UIMenu {
        let shown = FormatMenu.groups()
        try #require(shown.count == 2, "two groups")
        return try #require(shown[index] as? UIMenu)
      }

      private func commands(_ index: Int) throws -> [UICommand] {
        try group(index).children.map { try #require($0 as? UICommand, "\($0.title) is a command") }
      }

      @Test func the_format_menu_holds_the_web_s_styles_in_order() throws {
        #expect(try group(0).options.contains(.displayInline))
        #expect(try group(1).options.contains(.displayInline))
        #expect(
          try commands(0).map(\.title)
            == ["Body", "Heading 1", "Heading 2", "Heading 3", "Bullet", "Numbered", "To-do", "Quote"])
        #expect(try commands(1).map(\.title) == ["Bold", "Italic", "Underline", "Strike", "Code"])

        // The line styles call `setLineStyle(_:)` with the style's raw value; the text styles the line's own actions,
        // Bold, Italic and Underline the system's selectors.
        for (style, item) in zip(LineStyle.allCases, try commands(0)) {
          #expect(item.action == StyleKeys.setLineStyle, "\(style)")
          #expect(item.propertyList as? String == style.rawValue, "\(style)")
        }
        for (style, item) in zip(InlineStyle.allCases, try commands(1)) {
          #expect(item.action == StyleKeys.action(style), "\(style)")
        }
        #expect(try commands(1)[0].action == #selector(UIResponderStandardEditActions.toggleBoldface(_:)))
      }

      @Test func each_item_carries_its_key_where_the_mac_keeps_it() throws {
        func expectKey(_ item: UICommand, _ key: StyleKey) {
          let keyed = item as? UIKeyCommand
          if key.keptOnMac {
            #expect(keyed?.input == key.input, "\(item.title)")
            #expect(keyed?.modifierFlags == key.modifiers, "\(item.title)")
          } else {
            #expect(keyed == nil, "\(item.title) carries no key")
          }
        }
        for (style, item) in zip(LineStyle.allCases, try commands(0)) { expectKey(item, StyleKeys.key(style)) }
        for (style, item) in zip(InlineStyle.allCases, try commands(1)) { expectKey(item, StyleKeys.key(style)) }

        // What Task 5 measured: the eight block keys free, ⌘B kept, ⇧⌘S (Duplicate) and ⌘E (Use Selection for Find)
        // the system's.
        let heading2 = try #require(try commands(0)[2] as? UIKeyCommand)
        #expect(heading2.input == "2" && heading2.modifierFlags == [.alternate, .command])
        let quote = try #require(try commands(0)[7] as? UIKeyCommand)
        #expect(quote.input == "q" && quote.modifierFlags == [.alternate, .command])
        let bold = try #require(try commands(1)[0] as? UIKeyCommand)
        #expect(bold.input == "b" && bold.modifierFlags == .command)
        #expect(!(try commands(1)[3] is UIKeyCommand), "Strike: no key on the Mac")
        #expect(!(try commands(1)[4] is UIKeyCommand), "Code: no key on the Mac")
      }

      @Test func a_line_style_item_sets_the_kind() throws {
        let screen = try Screen.editing([block("p", "paragraph", text: "plain words")])
        let typedIn = try screen.focus(0)
        let heading2 = try #require(try commands(0).first { $0.title == "Heading 2" })

        // Sent as the menu sends it: to the responder that offers it, the focused line (its `canPerformAction`), with
        // the item as the sender. The hosted test's `UIApplication.sendAction` delivers nothing (measured: false with a
        // nil target and with the line as target), so the item's own action is performed on the responder the chain
        // finds.
        let taker = try #require(
          typedIn.target(forAction: heading2.action, withSender: heading2) as? LineTextView,
          "the focused line takes the item")
        #expect(taker === typedIn)
        _ = taker.perform(heading2.action, with: heading2)

        let made = try #require(try screen.blocks().first)
        #expect(made.type == "heading" && made.props["level"]?.intValue == 2)
        #expect(InlineContent(made.content).plain == "plain words")
      }
    }
  }
#endif
