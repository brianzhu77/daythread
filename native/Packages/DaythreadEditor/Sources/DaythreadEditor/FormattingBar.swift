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
      var insert, outdent, indent, undo, redo, hideKeyboard: () -> Void
    }

    let toolbar: UIToolbar
    let lineStyleItem: UIBarButtonItem
    let insertItem: UIBarButtonItem
    let outdentItem: UIBarButtonItem
    let indentItem: UIBarButtonItem
    let undoItem: UIBarButtonItem
    let redoItem: UIBarButtonItem
    let hideKeyboardItem: UIBarButtonItem

    init(actions: Actions) {
      func item(_ label: String, _ symbol: String, _ act: @escaping () -> Void) -> UIBarButtonItem {
        let made = UIBarButtonItem(primaryAction: UIAction(title: label, image: UIImage(systemName: symbol)) { _ in act() })
        made.accessibilityLabel = label
        return made
      }
      // Aa and `+` stand in their places, off, until their menu and list are built.
      lineStyleItem = item("Line style", "textformat") {}
      insertItem = item("Insert block", "plus", actions.insert)
      outdentItem = item("Outdent", "decrease.indent", actions.outdent)
      indentItem = item("Indent", "increase.indent", actions.indent)
      undoItem = item("Undo", "arrow.uturn.backward", actions.undo)
      redoItem = item("Redo", "arrow.uturn.forward", actions.redo)
      hideKeyboardItem = item("Hide keyboard", "keyboard.chevron.compact.down", actions.hideKeyboard)
      lineStyleItem.isEnabled = false
      insertItem.isEnabled = false
      // The system sizes an input accessory by its own height; the width follows the keyboard's.
      toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
      toolbar.items = [
        lineStyleItem, insertItem, .flexibleSpace(), outdentItem, indentItem, .flexibleSpace(), undoItem, redoItem,
        .flexibleSpace(), hideKeyboardItem,
      ]
      toolbar.sizeToFit()
    }

    /// Each item's state from `state`, set only where it changes: a keystroke sets nothing that stayed the same.
    func show(_ state: BarState) {
      set(outdentItem, state.canOutdent)
      set(indentItem, state.canIndent)
      set(undoItem, state.canUndo)
      set(redoItem, state.canRedo)
    }

    private func set(_ item: UIBarButtonItem, _ enabled: Bool) {
      if item.isEnabled != enabled { item.isEnabled = enabled }
    }

    /// Aa's menu of the eight line styles (empty until Aa's menu is built).
    func lineStyleMenu(for state: BarState) -> UIMenu {
      UIMenu(children: [])
    }
  }
#endif
