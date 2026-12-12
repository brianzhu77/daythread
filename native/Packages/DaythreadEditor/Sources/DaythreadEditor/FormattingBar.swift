#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// What the bar shows; the row facts are read at a new row or after a redraw, the rest at every refresh.
  struct BarState: Equatable {
    /// The line's style; nil: Aa off (Ruling 4).
    var style: LineStyle?
    /// `+`: not in a to-do (D98), not over a selection (Ruling 2).
    var canInsert: Bool
    /// `canPress(.shiftTab, at:)`.
    var canOutdent: Bool
    /// `canPress(.tab, at:)`.
    var canIndent: Bool
    /// The focused line's own undo manager (Ruling 10).
    var canUndo: Bool
    var canRedo: Bool
  }

  /// Where the bar's items go, by the idiom (Ruling 9): the phone's keyboard accessory, iPad's shortcuts bar, nothing
  /// on the Mac.
  enum BarPlacement { case accessory, assistantItem, none }

  /// The phone's formatting bar (§19.7, D86): one system toolbar, the focused line's input accessory, in the web's
  /// order less Comment and the dot. Plain bar items, each the system's symbol and the web's label; nothing restyled.
  @MainActor
  final class FormattingBar {
    struct Actions {
      var lineStyle: (LineStyle) -> Void
      /// Whether the line takes `style` (`canSetLineStyle`): asked when Aa's menu opens, never per keystroke.
      var canSet: (LineStyle) -> Bool
      var insert, outdent, indent, undo, redo, hideKeyboard: () -> Void
    }

    /// The view the keyboard shows above it: a plain container holding `toolbar` at its full size. With the toolbar
    /// itself as the accessory UIKit logged a layout feedback loop in the keyboard's item container as keyboards came
    /// and went; with a plain view it logs none.
    let accessory: UIView
    let toolbar: UIToolbar
    let lineStyleItem: UIBarButtonItem
    let insertItem: UIBarButtonItem
    let outdentItem: UIBarButtonItem
    let indentItem: UIBarButtonItem
    let undoItem: UIBarButtonItem
    let redoItem: UIBarButtonItem
    let hideKeyboardItem: UIBarButtonItem
    private let actions: Actions
    /// What the bar shows now: Aa's menu reads it when it opens.
    private var shown: BarState?

    init(actions: Actions) {
      self.actions = actions
      // The toolbar lays its glass groups out at their natural width, centred, and does not shrink them: at the
      // default symbol scale the seven items are 419 points wide, wider than a 402-point phone, and the first and
      // last groups were cut at the screen's edges. At the medium scale they are 390.
      func symbol(_ name: String) -> UIImage? {
        UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(scale: .medium))
      }
      func item(_ label: String, _ name: String, _ act: @escaping () -> Void) -> UIBarButtonItem {
        let made = UIBarButtonItem(primaryAction: UIAction(title: label, image: symbol(name)) { _ in act() })
        made.accessibilityLabel = label
        return made
      }
      // Aa is a menu and nothing else: a tap opens it. Its items are made when it opens (`uncached`), from the state
      // shown then, so nothing of it is read per keystroke or per row.
      lineStyleItem = UIBarButtonItem(title: "Line style", image: symbol("textformat"), primaryAction: nil, menu: nil)
      lineStyleItem.accessibilityLabel = "Line style"
      insertItem = item("Insert block", "plus", actions.insert)
      outdentItem = item("Outdent", "decrease.indent", actions.outdent)
      indentItem = item("Indent", "increase.indent", actions.indent)
      undoItem = item("Undo", "arrow.uturn.backward", actions.undo)
      redoItem = item("Redo", "arrow.uturn.forward", actions.redo)
      hideKeyboardItem = item("Hide keyboard", "keyboard.chevron.compact.down", actions.hideKeyboard)
      lineStyleItem.isEnabled = false
      insertItem.isEnabled = false
      toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
      toolbar.items = [
        lineStyleItem, insertItem, .flexibleSpace(), outdentItem, indentItem, .flexibleSpace(), undoItem, redoItem,
        .flexibleSpace(), hideKeyboardItem,
      ]
      toolbar.sizeToFit()
      // The keyboard gives its accessory the keyboard's width and keeps the accessory's own height.
      accessory = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: toolbar.frame.height))
      accessory.autoresizingMask = .flexibleWidth
      toolbar.frame = accessory.bounds
      toolbar.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      accessory.addSubview(toolbar)
      lineStyleItem.menu = UIMenu(children: [
        UIDeferredMenuElement.uncached { [weak self] completion in
          guard let self, let state = self.shown else { return completion([]) }
          completion(self.lineStyleMenu(for: state).children)
        }
      ])
    }

    /// Each item's state from `state`, set only where it changes: a keystroke sets nothing that stayed the same.
    func show(_ state: BarState) {
      shown = state
      set(lineStyleItem, state.style != nil)
      set(insertItem, state.canInsert)
      set(outdentItem, state.canOutdent)
      set(indentItem, state.canIndent)
      set(undoItem, state.canUndo)
      set(redoItem, state.canRedo)
    }

    private func set(_ item: UIBarButtonItem, _ enabled: Bool) {
      if item.isEnabled != enabled { item.isEnabled = enabled }
    }

    /// Aa's menu: the eight line styles in the web's order, the line's own checked and on (Ruling 4), each other off
    /// where the line would not take it (`canSet`: D90 on a to-do, D94 for a heading); an item sets the line's style.
    func lineStyleMenu(for state: BarState) -> UIMenu {
      UIMenu(
        children: LineStyle.allCases.map { style in
          let checked = style == state.style
          let lineStyle = actions.lineStyle
          return UIAction(
            title: style.title, attributes: checked || actions.canSet(style) ? [] : .disabled,
            state: checked ? .on : .off
          ) { _ in lineStyle(style) }
        })
    }
  }
#endif
