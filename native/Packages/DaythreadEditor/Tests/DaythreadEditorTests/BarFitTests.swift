#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// The phone's bar fits every phone and every text size (§19.7, the controller's P16): at the window widths of the
    /// phones iOS 26 runs on, from the default text size to the largest, the seven items are drawn whole, at least 4
    /// points clear of the window's sides, in their order.
    ///
    /// The bar is laid out in a window of its own at the width and size: the keyboard's window takes neither the
    /// screen window's traits nor a width a test gives it, and this simulator is 402 points wide.
    @MainActor
    @Suite struct BarFitTests {
      private static let labels = [
        "Line style", "Insert block", "Outdent", "Indent", "Undo", "Redo", "Hide keyboard",
      ]

      /// The window widths of the phones iOS 26 runs on, in points.
      nonisolated static let widths: [CGFloat] = [375, 390, 393, 402]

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

      /// The button frames once the toolbar has drawn one control for each item and two reads a turn apart agree
      /// (the toolbar lays its items out in the turns after its own layout).
      private func settledButtonFrames(_ shown: Shown) -> [CGRect] {
        var last: [CGRect] = []
        let ceiling = Date().addingTimeInterval(5)
        while Date() < ceiling {
          RunLoop.current.run(until: Date().addingTimeInterval(0.05))
          shown.window.layoutIfNeeded()
          let frames = buttonFrames(shown)
          if frames.count == Self.labels.count, frames == last { return frames }
          last = frames
        }
        return last
      }

      nonisolated private static let categories: [UIContentSizeCategory] = [.large, .accessibilityExtraExtraExtraLarge]

      @Test(arguments: widths, categories)
      func the_seven_items_are_whole_and_clear_of_the_window_s_sides(
        width: CGFloat, category: UIContentSizeCategory
      ) throws {
        let shown = show(width: width, category: category)
        defer { shown.window.isHidden = true }
        let buttons = settledButtonFrames(shown)
        let drawnFrames = drawnFrames(shown)
        let printed = buttons.map { "(\($0.minX), \($0.width) x \($0.height))" }.joined(separator: " ")

        let shownLabels = (shown.shownBar.toolbar.items ?? []).filter { $0.image != nil }.map(\.accessibilityLabel)
        #expect(shownLabels == Self.labels, "the items' order at \(width), \(category.rawValue)")
        #expect(buttons.count == Self.labels.count, "one button for each item at \(width), \(category.rawValue)")
        let left = drawnFrames.map(\.minX).min() ?? 0
        let right = width - (drawnFrames.map(\.maxX).max() ?? width)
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
        print("BAR-FIT \(Int(width)) \(category.rawValue) drawn \(left)...\(width - right) buttons \(printed)")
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
        #expect(settledButtonFrames(shown).count == Self.labels.count)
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
