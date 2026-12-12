#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// The phone's bar fits every phone and every text size (§19.7, the controller's P16 and P28): at the window widths
    /// of the phones iOS 26 runs on, Display Zoom's included, from the default text size to the largest, the items are
    /// drawn whole, at least 4 points clear of the window's sides, in their order: the seven from 368 points, and below
    /// that, where the seven cannot fit, five, Undo and Redo left out (P28).
    ///
    /// The bar is laid out in a window of its own at the width and size: the keyboard's window takes neither the
    /// screen window's traits nor a width a test gives it, and this simulator is 402 points wide.
    @MainActor
    @Suite struct BarFitTests {
      private static let sevenLabels = [
        "Line style", "Insert block", "Outdent", "Indent", "Undo", "Redo", "Hide keyboard",
      ]
      private static let fiveLabels = ["Line style", "Insert block", "Outdent", "Indent", "Hide keyboard"]
      /// The items' symbols, in the bar's order.
      private static let symbolNames = [
        "textformat", "plus", "decrease.indent", "increase.indent", "arrow.uturn.backward", "arrow.uturn.forward",
        "keyboard.chevron.compact.down",
      ]

      /// The window widths of the phones iOS 26 runs on, in points: 320 and 347 are a 375- and a 402-point phone with
      /// Display Zoom; 367 and 369 stand either side of 368, below which the seven do not fit (P28).
      nonisolated static let widths: [CGFloat] = [320, 347, 367, 369, 375, 390, 393, 402]

      /// What each width shows: the labels, the glass capsules, and whether the symbols are at the small scale.
      private static func expected(at width: CGFloat) -> (labels: [String], capsules: Int, small: Bool) {
        switch width {
        case ..<368: (fiveLabels, 2, false)
        case ..<377.34: (sevenLabels, 1, true)
        case ..<382: (sevenLabels, 1, false)
        case ..<390.34: (sevenLabels, 2, false)
        case ..<398: (sevenLabels, 3, false)
        default: (sevenLabels, 4, false)
        }
      }

      private func makeBar() -> FormattingBar {
        FormattingBar(
          actions: FormattingBar.Actions(
            lineStyle: { _ in }, canSet: { _ in true }, insert: {}, outdent: {}, indent: {}, undo: {}, redo: {},
            hideKeyboard: {}))
      }

      /// A bar's accessory laid out as the keyboard lays it: the window's full width, at the text size `category`.
      @MainActor
      private struct Shown {
        let window: UIWindow
        let shownBar: FormattingBar
        var accessory: UIView { shownBar.accessory }
      }

      private func show(width: CGFloat, category: UIContentSizeCategory) -> Shown {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: 300))
        window.traitOverrides.preferredContentSizeCategory = category
        window.isHidden = false
        let shownBar = makeBar()
        let accessory = shownBar.accessory
        accessory.frame = CGRect(x: 0, y: 100, width: width, height: accessory.frame.height)
        window.addSubview(accessory)
        window.layoutIfNeeded()
        return Shown(window: window, shownBar: shownBar)
      }

      /// The controls the toolbar draws for its items, in the accessory's space, left to right.
      private func buttonFrames(_ shown: Shown) -> [CGRect] {
        func controls(in view: UIView) -> [UIControl] {
          view.subviews.flatMap { sub -> [UIControl] in
            if let control = sub as? UIControl, !control.isHidden { return [control] }
            return controls(in: sub)
          }
        }
        return controls(in: shown.shownBar.toolbar).map { $0.convert($0.bounds, to: shown.accessory) }
          .sorted { $0.minX < $1.minX }
      }

      /// Everything the toolbar draws, in the accessory's space: each visible view under it with a size (the glass
      /// capsules, the buttons, their symbols), less the layer as wide as the toolbar that hosts them.
      private func drawnFrames(_ shown: Shown) -> [CGRect] {
        let toolbar = shown.shownBar.toolbar
        func drawn(in view: UIView) -> [CGRect] {
          view.subviews.filter { !$0.isHidden && $0.alpha > 0 }.flatMap { sub -> [CGRect] in
            let frame = sub.convert(sub.bounds, to: toolbar)
            let own = frame.width > 0 && frame.height > 0 && frame != toolbar.bounds ? [frame] : []
            return own + drawn(in: sub)
          }
        }
        return drawn(in: toolbar).map { toolbar.convert($0, to: shown.accessory) }
      }

      /// The button frames once the toolbar has drawn one control for each item shown and two reads a turn apart agree
      /// (the toolbar lays its items out in the turns after its own layout).
      private func settledButtonFrames(_ shown: Shown) -> [CGRect] {
        var last: [CGRect] = []
        let ceiling = Date().addingTimeInterval(5)
        while Date() < ceiling {
          RunLoop.current.run(until: Date().addingTimeInterval(0.05))
          shown.window.layoutIfNeeded()
          let frames = buttonFrames(shown)
          let itemCount = (shown.shownBar.toolbar.items ?? []).filter { $0.image != nil }.count
          if frames.count == itemCount, frames == last { return frames }
          last = frames
        }
        return last
      }

      /// The toolbar's items now: the labels of those with a symbol, in order, and the capsules (the flexible spaces
      /// part them).
      private func toolbarShows(_ shown: Shown) -> (labels: [String?], capsules: Int) {
        let shownItems = shown.shownBar.toolbar.items ?? []
        return (shownItems.filter { $0.image != nil }.map(\.accessibilityLabel), shownItems.filter { $0.image == nil }.count + 1)
      }

      /// Whether each of the seven items' symbols is drawn at `scale` (its size is that symbol's at that scale).
      private func symbolsAre(_ scale: UIImage.SymbolScale, in shownBar: FormattingBar) -> Bool {
        let seven = [
          shownBar.lineStyleItem, shownBar.insertItem, shownBar.outdentItem, shownBar.indentItem, shownBar.undoItem,
          shownBar.redoItem, shownBar.hideKeyboardItem,
        ]
        return zip(seven, Self.symbolNames).allSatisfy { item, name in
          item.image?.size == UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(scale: scale))?.size
        }
      }

      nonisolated private static let categories: [UIContentSizeCategory] = [.large, .accessibilityExtraExtraExtraLarge]

      @Test(arguments: widths, categories)
      func the_seven_items_are_whole_and_clear_of_the_window_s_sides(
        width: CGFloat, category: UIContentSizeCategory
      ) throws {
        let shown = show(width: width, category: category)
        defer { shown.window.isHidden = true }
        let buttons = settledButtonFrames(shown)
        let drawn = drawnFrames(shown)
        let printed = buttons.map { "(\($0.minX), \($0.width) x \($0.height))" }.joined(separator: " ")
        let wanted = Self.expected(at: width)
        let toolbarNow = toolbarShows(shown)

        #expect(toolbarNow.labels == wanted.labels, "the items and their order at \(width), \(category.rawValue)")
        #expect(buttons.count == wanted.labels.count, "one button for each item at \(width), \(category.rawValue)")
        #expect(toolbarNow.capsules == wanted.capsules, "the capsules at \(width), \(category.rawValue)")
        #expect(
          symbolsAre(wanted.small ? .small : .medium, in: shown.shownBar), "the symbols' scale at \(width), \(category.rawValue)")
        let left = drawn.map(\.minX).min() ?? 0
        let right = width - (drawn.map(\.maxX).max() ?? width)
        #expect(left >= 4, "the bar drawn from \(left) at \(width), \(category.rawValue): \(printed)")
        #expect(right >= 4, "the bar drawn to \(right) from the right at \(width), \(category.rawValue): \(printed)")
        for (one, next) in zip(buttons, buttons.dropFirst()) {
          #expect(one.maxX <= next.minX, "buttons \(one) and \(next) overlap at \(width), \(category.rawValue)")
        }
        // The system's own bar buttons are 38 by 38 at the least (measured at every width, size and scale): none is
        // made smaller.
        for frame in buttons {
          #expect(frame.width >= 38 - 0.01 && frame.height >= 38 - 0.01, "a button \(frame) at \(width), \(category.rawValue)")
        }
        print("BAR-FIT \(Int(width)) \(category.rawValue) \(toolbarNow.labels.count) items in \(toolbarNow.capsules) drawn \(left)...\(width - right) buttons \(printed)")
      }

      /// The layout is chosen when the width changes, and only then: a layout pass at the same width chooses nothing.
      @Test func the_layout_is_chosen_when_the_width_changes() throws {
        let shown = show(width: 402, category: .large)
        defer { shown.window.isHidden = true }
        _ = settledButtonFrames(shown)
        let chosen = shown.shownBar.layoutChoices

        shown.accessory.setNeedsLayout()
        shown.window.layoutIfNeeded()
        #expect(shown.shownBar.layoutChoices == chosen, "a layout pass at the same width chose again")

        shown.accessory.frame.size.width = 375
        shown.window.layoutIfNeeded()
        #expect(shown.shownBar.layoutChoices == chosen + 1)
        #expect(settledButtonFrames(shown).count == Self.sevenLabels.count)
      }

      /// The accessory chooses a layout only in a window: laid out first at the width it is made at (320) outside one,
      /// it chooses nothing, and shown in a 402-point window it chooses once, four capsules, the symbols never small.
      @Test func the_first_show_chooses_once_from_the_window_s_width() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 300))
        window.isHidden = false
        defer { window.isHidden = true }
        let shownBar = makeBar()
        let accessory = shownBar.accessory
        accessory.layoutIfNeeded()
        #expect(shownBar.layoutChoices == 0, "a layout chosen outside a window, at \(accessory.bounds.width)")
        #expect(symbolsAre(.medium, in: shownBar), "the symbols swapped outside a window")

        accessory.frame = CGRect(x: 0, y: 100, width: 402, height: accessory.frame.height)
        window.addSubview(accessory)
        window.layoutIfNeeded()
        let shown = Shown(window: window, shownBar: shownBar)
        #expect(settledButtonFrames(shown).count == Self.sevenLabels.count)
        #expect(shownBar.layoutChoices == 1, "the first show chose \(shownBar.layoutChoices) times")
        #expect(toolbarShows(shown).capsules == 4)
        #expect(symbolsAre(.medium, in: shownBar), "the symbols not at the medium scale at 402")
      }

      /// A regroup keeps every item's state: down from 402 through every layout to five items at 320 and back, an
      /// item turned off stays off (its control drawn off), one turned on stays on, and what `show` sets while Undo
      /// and Redo are left out is theirs when they come back; back at 402, seven items in four capsules at the medium
      /// scale (the reviewer's Minor 4, P28).
      @Test func a_regroup_keeps_each_item_s_state_and_402_restores_the_four_capsules() throws {
        let shown = show(width: 402, category: .large)
        defer { shown.window.isHidden = true }
        let shownBar = shown.shownBar
        shownBar.show(
          BarState(style: .bullet, canInsert: true, canOutdent: false, canIndent: true, canUndo: true, canRedo: false))
        for width in [CGFloat(402), 393, 390, 375, 347, 320] {
          shown.accessory.frame.size.width = width
          shown.window.layoutIfNeeded()
          let buttons = settledButtonFrames(shown)
          #expect(buttons.count == Self.expected(at: width).labels.count, "the buttons at \(width)")
          #expect(!shownBar.outdentItem.isEnabled, "Outdent turned on by the regroup at \(width)")
          let controls = buttonControls(shown)
          #expect(controls.count > 2 && !controls[2].isEnabled, "Outdent's control drawn on at \(width)")
          #expect(controls.count > 3 && controls[3].isEnabled, "Indent's control drawn off at \(width)")
          #expect(shownBar.undoItem.isEnabled && !shownBar.redoItem.isEnabled, "Undo's or Redo's state at \(width)")
        }
        shownBar.show(
          BarState(style: .bullet, canInsert: true, canOutdent: false, canIndent: true, canUndo: false, canRedo: true))

        shown.accessory.frame.size.width = 402
        shown.window.layoutIfNeeded()
        #expect(settledButtonFrames(shown).count == Self.sevenLabels.count)
        let toolbarNow = toolbarShows(shown)
        #expect(toolbarNow.labels == Self.sevenLabels, "the seven back at 402")
        #expect(toolbarNow.capsules == 4, "four capsules back at 402")
        #expect(symbolsAre(.medium, in: shownBar), "the symbols not back at the medium scale")
        let controls = buttonControls(shown)
        #expect(controls.count == 7 && !controls[2].isEnabled && !controls[4].isEnabled && controls[5].isEnabled,
          "Outdent, Undo and Redo drawn as last shown")
      }

      /// The toolbar's controls, left to right.
      private func buttonControls(_ shown: Shown) -> [UIControl] {
        func controls(in view: UIView) -> [UIControl] {
          view.subviews.flatMap { sub -> [UIControl] in
            if let control = sub as? UIControl, !control.isHidden { return [control] }
            return controls(in: sub)
          }
        }
        return controls(in: shown.shownBar.toolbar).sorted {
          $0.convert($0.bounds, to: shown.accessory).minX < $1.convert($1.bounds, to: shown.accessory).minX
        }
      }

      /// A keystroke chooses no layout (the cost rule): the bar's layout follows the width, never the words.
      @Test func a_keystroke_chooses_no_layout() throws {
        let screen = try Screen.editing([
          block("a", "bulletListItem", text: "a"), block("b", "bulletListItem", text: "b"),
        ])
        screen.controller.barPlacement = .accessory
        let typedIn = try screen.focus(1)
        let shownBar = screen.controller.formattingBar
        #expect(screen.wait { shownBar.accessory.window != nil && shownBar.layoutChoices > 0 }, "the bar never laid out")
        let chosen = shownBar.layoutChoices

        for _ in 0..<3 { typedIn.insertText("y") }
        #expect(screen.wait { typedIn.undoManager?.groupingLevel == 0 })

        #expect(shownBar.layoutChoices == chosen, "a keystroke chose the bar's layout")
      }
    }
  }
#endif
