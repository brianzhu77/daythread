#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// The bar for VoiceOver and at the accessibility sizes, and iPad's shortcuts bar (§19.7, D87, Ruling 9).
    ///
    /// Measured (Task 9, Step 1): a hosted test has no accessibility runtime, so the toolbar's buttons expose no
    /// element (no label, no traits) in the view tree; VoiceOver reads each item's `accessibilityLabel` and
    /// `isEnabled`, which these tests read. What the runtime makes of them is read by `BarUITests` through XCUI.
    /// The toolbar has no large-content viewer of its own, so the bar adds one.
    @MainActor
    @Suite struct BarAccessTests {
      /// A bullet `a`, a bullet `b`, a to-do `t`.
      private enum Row: Int { case a, b, t }

      private func page() -> [Block] {
        [
          block("a", "bulletListItem", text: "a"), block("b", "bulletListItem", text: "b"),
          Block(
            id: "t", type: "task",
            props: [
              "taskId": .string("editor-task:t"), "role": .string("plan"), "planDate": .string("2026-10-22"),
            ],
            content: .array([run("t")])),
        ]
      }

      private static let labels = [
        "Line style", "Insert block", "Outdent", "Indent", "Undo", "Redo", "Hide keyboard",
      ]

      private func barScreen(
        _ placement: BarPlacement, category: UIContentSizeCategory = .large
      ) throws -> Screen {
        let screen = try Screen.editing(page(), category: category)
        screen.controller.barPlacement = placement
        return screen
      }

      /// The toolbar's items less its spaces, in order.
      private func toolbarItems(_ shownBar: FormattingBar) -> [UIBarButtonItem] {
        (shownBar.toolbar.items ?? []).filter { $0.image != nil || $0.title != nil }
      }

      @Test func the_items_say_their_names() throws {
        let screen = try barScreen(.accessory)
        try screen.focus(Row.b.rawValue)
        let shownBar = screen.controller.formattingBar

        #expect(toolbarItems(shownBar).map(\.accessibilityLabel) == Self.labels)
        // No title is drawn beside a symbol: the bar's width is measured with symbols alone.
        #expect(toolbarItems(shownBar).allSatisfy { $0.image != nil })

        let groups = shownBar.assistantGroups()
        #expect(groups.leading.barButtonItems.map(\.accessibilityLabel) == ["Line style", "Insert block"])
        #expect(groups.trailing.barButtonItems.map(\.accessibilityLabel) == ["Outdent", "Indent"])
      }

      @Test func an_item_that_is_off_says_so() throws {
        let screen = try barScreen(.accessory)
        let shownBar = screen.controller.formattingBar
        let groups = shownBar.assistantGroups()
        let ipadIndent = try #require(groups.trailing.barButtonItems.last)

        try screen.focus(Row.a.rawValue)
        #expect(!shownBar.indentItem.isEnabled, "Indent on in a, the first line")
        #expect(!ipadIndent.isEnabled, "iPad's Indent on in a")

        try screen.focus(Row.b.rawValue)
        #expect(shownBar.indentItem.isEnabled, "Indent off in b")
        #expect(ipadIndent.isEnabled, "iPad's Indent off in b")
      }

      @Test func at_the_accessibility_sizes_the_bar_shows_the_large_content_viewer() throws {
        let screen = try barScreen(.none, category: .accessibilityExtraExtraExtraLarge)
        let shownBar = FormattingBar(actions: FormattingBar.Actions(
          lineStyle: { _ in }, canSet: { _ in true }, insert: {}, outdent: {}, indent: {}, undo: {}, redo: {},
          hideKeyboard: {}))
        // The bar's own, in the screen's window at the accessibility size (the keyboard's window has its own traits).
        shownBar.accessory.frame = CGRect(x: 0, y: 700, width: 390, height: shownBar.accessory.frame.height)
        screen.window.addSubview(shownBar.accessory)
        defer { shownBar.accessory.removeFromSuperview() }

        let viewers = shownBar.toolbar.interactions.compactMap { $0 as? UILargeContentViewerInteraction }
        try #require(viewers.count == 1, "the toolbar's interactions: \(shownBar.toolbar.interactions)")
        let viewer = try #require(viewers.first)
        #expect(viewer.delegate === shownBar)

        let buttons = { shownBar.buttonFrames() }
        #expect(screen.wait { shownBar.accessory.layoutIfNeeded(); return buttons().count == Self.labels.count })
        let frames = buttons()
        #expect(frames.count == Self.labels.count, "the toolbar's buttons: \(frames)")
        let delegate = try #require(viewer.delegate)
        let shown = frames.map { delegate.largeContentViewerInteraction?(viewer, itemAt: CGPoint(x: $0.midX, y: $0.midY)) }
        #expect(shown.map { $0?.largeContentTitle } == Self.labels)
        #expect(shown.allSatisfy { $0?.largeContentImage != nil && $0?.showsLargeContentViewer == true })
        #expect(toolbarItems(shownBar).allSatisfy { $0.largeContentSizeImage != nil })
        // Between two groups there is no item.
        let gap = CGPoint(x: (frames[1].maxX + frames[2].minX) / 2, y: frames[1].midY)
        #expect(delegate.largeContentViewerInteraction?(viewer, itemAt: gap) == nil)
      }

      @Test func lifting_on_an_item_in_the_viewer_acts_and_on_an_off_one_does_nothing() throws {
        let screen = try barScreen(.none, category: .accessibilityExtraExtraExtraLarge)
        var acted: [String] = []
        let shownBar = FormattingBar(actions: FormattingBar.Actions(
          lineStyle: { _ in }, canSet: { _ in true }, insert: { acted.append("insert") },
          outdent: { acted.append("outdent") }, indent: { acted.append("indent") }, undo: {}, redo: {},
          hideKeyboard: { acted.append("hide") }))
        shownBar.show(
          BarState(style: .bullet, canInsert: true, canOutdent: false, canIndent: true, canUndo: false, canRedo: false))
        shownBar.accessory.frame = CGRect(x: 0, y: 700, width: 390, height: shownBar.accessory.frame.height)
        screen.window.addSubview(shownBar.accessory)
        defer { shownBar.accessory.removeFromSuperview() }
        let viewer = try #require(shownBar.toolbar.interactions.compactMap { $0 as? UILargeContentViewerInteraction }.first)
        let delegate = try #require(viewer.delegate)
        #expect(screen.wait { shownBar.accessory.layoutIfNeeded(); return shownBar.buttonFrames().count == 7 })
        let frames = shownBar.buttonFrames()
        try #require(frames.count == 7)

        for index in [2, 3, 6] {
          let point = CGPoint(x: frames[index].midX, y: frames[index].midY)
          let item = delegate.largeContentViewerInteraction?(viewer, itemAt: point)
          delegate.largeContentViewerInteraction?(viewer, didEndOn: item, at: point)
        }

        #expect(acted == ["indent", "hide"], "Outdent is off")
      }

      @Test func ipad_gets_the_groups_and_no_accessory() throws {
        let screen = try barScreen(.assistantItem)
        let unfocused = try screen.line(Row.b.rawValue)
        // The phone's defaults may be empty: a group of the system's stands in, and must stay where it is.
        let leadingSentinel = Self.systemGroup("Paste")
        let trailingSentinel = Self.systemGroup("Redo")
        unfocused.inputAssistantItem.leadingBarButtonGroups.append(leadingSentinel)
        unfocused.inputAssistantItem.trailingBarButtonGroups.append(trailingSentinel)
        let systemLeading = unfocused.inputAssistantItem.leadingBarButtonGroups
        let systemTrailing = unfocused.inputAssistantItem.trailingBarButtonGroups

        let typedIn = try screen.focus(Row.b.rawValue)

        #expect(typedIn.inputAccessoryView == nil)
        let shownBar = screen.controller.formattingBar
        let groups = shownBar.assistantGroups()
        let leading = typedIn.inputAssistantItem.leadingBarButtonGroups
        let trailing = typedIn.inputAssistantItem.trailingBarButtonGroups
        #expect(leading.count == systemLeading.count + 1 && zip(leading, systemLeading).allSatisfy { $0 === $1 })
        #expect(leading.last === groups.leading, "Aa and + after the system's leading groups")
        #expect(trailing.count == systemTrailing.count + 1 && zip(trailing.dropFirst(), systemTrailing).allSatisfy { $0 === $1 })
        #expect(trailing.first === groups.trailing, "outdent and indent before the system's trailing groups")
        #expect(leading.dropLast().last === leadingSentinel, "the system's leading group kept, before Aa")
        #expect(trailing.dropFirst().first === trailingSentinel, "the system's trailing group kept, after indent")
        #expect(groups.leading.barButtonItems.map(\.accessibilityLabel) == ["Line style", "Insert block"])
        #expect(groups.trailing.barButtonItems.map(\.accessibilityLabel) == ["Outdent", "Indent"])
        // Not the phone's items: an item is in one place at a time.
        let phoneItems: [UIBarButtonItem] = [
          shownBar.lineStyleItem, shownBar.insertItem, shownBar.outdentItem, shownBar.indentItem,
        ]
        let ipadItems = groups.leading.barButtonItems + groups.trailing.barButtonItems
        #expect(zip(ipadItems, phoneItems).allSatisfy { $0 !== $1 })

        let state = try #require(screen.controller.barState)
        #expect(ipadItems.map(\.isEnabled) == [state.style != nil, state.canInsert, state.canOutdent, state.canIndent])
        #expect(ipadItems.map(\.isEnabled) == [true, true, false, true], "b: a bullet, first under nothing")
        #expect(!shownBar.hasToolbar, "the phone's toolbar was made on iPad")

        // A move to another row: the same groups, the new row's states, still no second copy.
        let other = try screen.focus(Row.a.rawValue)
        #expect(other.inputAssistantItem.leadingBarButtonGroups.filter { $0 === groups.leading }.count == 1)
        #expect(!typedIn.inputAssistantItem.leadingBarButtonGroups.contains { $0 === groups.leading })
        #expect(!typedIn.inputAssistantItem.trailingBarButtonGroups.contains { $0 === groups.trailing })
        #expect(ipadItems.map(\.isEnabled) == [true, true, false, false], "a: indent off")

        // Aa's menu on iPad is the phone's.
        let aa = try #require(groups.leading.barButtonItems.first?.menu)
        #expect(aa.children.count == 1 && aa.children.first is UIDeferredMenuElement)
      }

      @Test func the_items_on_ipad_act_on_the_line() throws {
        let screen = try barScreen(.assistantItem)
        try screen.focus(Row.b.rawValue)
        let indent = try #require(screen.controller.formattingBar.assistantGroups().trailing.barButtonItems.last)

        try #require(indent.primaryAction, "iPad's Indent has no action").performWithSender(nil, target: nil)

        let nested = try screen.blocks().first { $0.id == "a" }?.children.map(\.id)
        #expect(nested == ["b"])
      }

      @Test func the_placement_goes_by_the_idiom() {
        #expect(DocumentViewController.barPlacement(for: .phone) == .accessory)
        #expect(DocumentViewController.barPlacement(for: .pad) == .assistantItem)
        #expect(DocumentViewController.barPlacement(for: .mac) == .none)
      }

      /// Only tests change the placement after load: the change leaves nothing of the old one on the focused line.
      @Test func a_change_of_placement_leaves_nothing_of_the_old_one() throws {
        let screen = try barScreen(.accessory)
        let typedIn = try screen.focus(Row.b.rawValue)
        let shownBar = screen.controller.formattingBar
        #expect(typedIn.inputAccessoryView === shownBar.accessory)
        let leadingSentinel = Self.systemGroup("Paste")
        let trailingSentinel = Self.systemGroup("Redo")
        typedIn.inputAssistantItem.leadingBarButtonGroups.append(leadingSentinel)
        typedIn.inputAssistantItem.trailingBarButtonGroups.append(trailingSentinel)

        screen.controller.barPlacement = .assistantItem
        let groups = shownBar.assistantGroups()
        #expect(typedIn.inputAccessoryView == nil)
        #expect(typedIn.inputAssistantItem.leadingBarButtonGroups.last === groups.leading)
        #expect(groups.trailing.barButtonItems.map(\.isEnabled) == [false, true], "the row's states shown")
        #expect(screen.controller.barState != nil)

        screen.controller.barPlacement = .none
        #expect(typedIn.inputAccessoryView == nil)
        #expect(!typedIn.inputAssistantItem.leadingBarButtonGroups.contains { $0 === groups.leading })
        #expect(!typedIn.inputAssistantItem.trailingBarButtonGroups.contains { $0 === groups.trailing })
        #expect(typedIn.inputAssistantItem.leadingBarButtonGroups.last === leadingSentinel, "the system's group taken")
        #expect(typedIn.inputAssistantItem.trailingBarButtonGroups.last === trailingSentinel, "the system's group taken")
        #expect(screen.controller.barState == nil, "a state shown by no bar")

        screen.controller.barPlacement = .accessory
        #expect(typedIn.inputAccessoryView === shownBar.accessory)
        #expect(screen.controller.barState?.canIndent == true)
      }

      /// The keyboard holder takes iPad's groups with the keyboard, as it takes the phone's accessory, so the
      /// shortcuts bar does not change while it holds the keyboard; the line takes them back with the keyboard, and
      /// the holder keeps none.
      @Test func the_holder_keeps_ipad_s_groups() throws {
        let screen = try barScreen(.assistantItem)
        let typedIn = try screen.focus(Row.b.rawValue)
        let groups = screen.controller.formattingBar.assistantGroups()

        screen.controller.holdKeyboard(from: typedIn)

        let holder = try #require(firstResponder(in: screen.window) as? UITextView)
        #expect(!(holder is LineTextView))
        #expect(holder.inputAssistantItem.leadingBarButtonGroups.last === groups.leading)
        #expect(holder.inputAssistantItem.trailingBarButtonGroups.first === groups.trailing)

        let back = try screen.focus(Row.b.rawValue)
        screen.controller.releaseKeyboardHold()

        #expect(back.isFirstResponder)
        #expect(back.inputAssistantItem.leadingBarButtonGroups.last === groups.leading, "the line has no Aa back")
        #expect(back.inputAssistantItem.trailingBarButtonGroups.first === groups.trailing)
        #expect(!holder.inputAssistantItem.leadingBarButtonGroups.contains { $0 === groups.leading }, "Aa in two bars")
        #expect(!holder.inputAssistantItem.trailingBarButtonGroups.contains { $0 === groups.trailing })
      }

      /// The keyboard reads the shortcuts bar as a line takes it: the groups are on the line when it is asked whether
      /// it may begin, before it is first responder, and on no other line.
      @Test func the_groups_are_on_the_line_before_it_takes_the_keyboard() throws {
        let screen = try barScreen(.assistantItem)
        let first = try screen.focus(Row.a.rawValue)
        let groups = screen.controller.formattingBar.assistantGroups()
        let unfocused = try screen.line(Row.b.rawValue)

        let mayBegin = unfocused.delegate?.textViewShouldBeginEditing?(unfocused)

        #expect(mayBegin == true)
        #expect(!unfocused.isFirstResponder)
        #expect(unfocused.inputAssistantItem.leadingBarButtonGroups.last === groups.leading)
        #expect(unfocused.inputAssistantItem.trailingBarButtonGroups.first === groups.trailing)
        #expect(!first.inputAssistantItem.leadingBarButtonGroups.contains { $0 === groups.leading }, "Aa in two bars")
      }

      /// The Mac's placement shows no bar: a hold of the keyboard makes none.
      @Test func on_the_mac_s_placement_a_hold_makes_no_bar() throws {
        let screen = try barScreen(.none)
        let typedIn = try screen.focus(Row.b.rawValue)

        screen.controller.holdKeyboard(from: typedIn)
        screen.controller.releaseKeyboardHold()

        #expect(!screen.controller.hasFormattingBar)
      }

      /// A group as the system's would be, to see that ours are added beside it.
      private static func systemGroup(_ title: String) -> UIBarButtonItemGroup {
        UIBarButtonItemGroup(
          barButtonItems: [UIBarButtonItem(title: title, style: .plain, target: nil, action: nil)],
          representativeItem: nil)
      }

      private func firstResponder(in view: UIView) -> UIView? {
        if view.isFirstResponder { return view }
        for sub in view.subviews { if let found = firstResponder(in: sub) { return found } }
        return nil
      }
    }
  }
#endif
