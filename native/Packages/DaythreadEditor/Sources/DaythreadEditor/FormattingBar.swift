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
  /// On iPad the same items but undo, redo and hide keyboard (the system's there) go in the shortcuts bar's groups
  /// (D87), items of their own; the toolbar is then never made. At the accessibility sizes the system's toolbar shows
  /// its own large-content viewer for each item, from its label and image (measured, Task 9's fix round).
  @MainActor
  final class FormattingBar {
    struct Actions {
      var lineStyle: (LineStyle) -> Void
      /// Whether the line takes `style` (`canSetLineStyle`): asked when Aa's menu opens, never per keystroke.
      var canSet: (LineStyle) -> Bool
      var insert, outdent, indent, undo, redo, hideKeyboard: () -> Void
    }

    /// iPad's items, in the line's `inputAssistantItem` (Ruling 9).
    private struct AssistantItems {
      let lineStyle, insert, outdent, indent: UIBarButtonItem
      let leading, trailing: UIBarButtonItemGroup
    }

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
    private var madeAccessory: UIView?
    private var madeToolbar: UIToolbar?
    private var assistantItems: AssistantItems?
    /// The shortcuts bar iPad's groups are in now: an item is in one place at a time.
    private weak var groupsShownIn: UITextInputAssistantItem?

    init(actions: Actions) {
      self.actions = actions
      lineStyleItem = Self.lineStyleItem()
      insertItem = Self.item("Insert block", "plus", actions.insert)
      outdentItem = Self.item("Outdent", "decrease.indent", actions.outdent)
      indentItem = Self.item("Indent", "increase.indent", actions.indent)
      undoItem = Self.item("Undo", "arrow.uturn.backward", actions.undo)
      redoItem = Self.item("Redo", "arrow.uturn.forward", actions.redo)
      hideKeyboardItem = Self.item("Hide keyboard", "keyboard.chevron.compact.down", actions.hideKeyboard)
      lineStyleItem.menu = deferredLineStyleMenu()
    }

    /// The view the keyboard shows above it: a plain container holding `toolbar` at its full size. With the toolbar
    /// itself as the accessory UIKit logged a layout feedback loop in the keyboard's item container as keyboards came
    /// and went; with a plain view it logs none. Made when first asked: only the phone asks.
    var accessory: UIView {
      if let madeAccessory { return madeAccessory }
      let bar = toolbar
      // The keyboard gives its accessory the keyboard's width and keeps the accessory's own height.
      let made = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: bar.frame.height))
      made.autoresizingMask = .flexibleWidth
      bar.frame = made.bounds
      bar.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      made.addSubview(bar)
      madeAccessory = made
      return made
    }

    /// The phone's toolbar, made when first asked.
    var toolbar: UIToolbar {
      if let madeToolbar { return madeToolbar }
      let made = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
      made.items = [
        lineStyleItem, insertItem, .flexibleSpace(), outdentItem, indentItem, .flexibleSpace(), undoItem, redoItem,
        .flexibleSpace(), hideKeyboardItem,
      ]
      made.sizeToFit()
      madeToolbar = made
      return made
    }

    /// Whether the phone's toolbar was made (tests: iPad never makes it).
    var hasToolbar: Bool { madeToolbar != nil }

    /// iPad's groups for the line's shortcuts bar: Aa and `+` leading, outdent and indent trailing (D87), items of
    /// their own (an item is in one place at a time), showing what the bar shows. Made once.
    func assistantGroups() -> (leading: UIBarButtonItemGroup, trailing: UIBarButtonItemGroup) {
      if let assistantItems { return (assistantItems.leading, assistantItems.trailing) }
      let lineStyle = Self.lineStyleItem()
      lineStyle.menu = deferredLineStyleMenu()
      let insert = Self.item("Insert block", "plus", actions.insert)
      let outdent = Self.item("Outdent", "decrease.indent", actions.outdent)
      let indent = Self.item("Indent", "increase.indent", actions.indent)
      let made = AssistantItems(
        lineStyle: lineStyle, insert: insert, outdent: outdent, indent: indent,
        leading: UIBarButtonItemGroup(barButtonItems: [lineStyle, insert], representativeItem: nil),
        trailing: UIBarButtonItemGroup(barButtonItems: [outdent, indent], representativeItem: nil))
      assistantItems = made
      if let shown { show(shown) }
      return (made.leading, made.trailing)
    }

    /// iPad's groups added to the system's own in `assistant` (Ruling 9): Aa and `+` after its leading groups, outdent
    /// and indent before its trailing ones; its undo, redo and paste stay. They leave the shortcuts bar they were in.
    func placeGroups(in assistant: UITextInputAssistantItem) {
      let groups = assistantGroups()
      if let shownIn = groupsShownIn, shownIn !== assistant { removeGroups() }
      groupsShownIn = assistant
      assistant.leadingBarButtonGroups = assistant.leadingBarButtonGroups.filter { $0 !== groups.leading } + [groups.leading]
      assistant.trailingBarButtonGroups =
        [groups.trailing] + assistant.trailingBarButtonGroups.filter { $0 !== groups.trailing }
    }

    /// iPad's groups taken out of the shortcuts bar they are in, the system's left as they are.
    func removeGroups() {
      guard let assistantItems, let assistant = groupsShownIn else { return }
      groupsShownIn = nil
      if assistant.leadingBarButtonGroups.contains(where: { $0 === assistantItems.leading }) {
        assistant.leadingBarButtonGroups.removeAll { $0 === assistantItems.leading }
      }
      if assistant.trailingBarButtonGroups.contains(where: { $0 === assistantItems.trailing }) {
        assistant.trailingBarButtonGroups.removeAll { $0 === assistantItems.trailing }
      }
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
      if let assistantItems {
        set(assistantItems.lineStyle, state.style != nil)
        set(assistantItems.insert, state.canInsert)
        set(assistantItems.outdent, state.canOutdent)
        set(assistantItems.indent, state.canIndent)
      }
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

    /// Aa's menu as a bar item carries it: one element whose items are made when it opens (`uncached`), from the
    /// state shown then, so nothing of it is read per keystroke or per row.
    private func deferredLineStyleMenu() -> UIMenu {
      UIMenu(children: [
        UIDeferredMenuElement.uncached { [weak self] completion in
          guard let self, let state = self.shown else { return completion([]) }
          completion(self.lineStyleMenu(for: state).children)
        }
      ])
    }

    // MARK: the items

    /// The toolbar lays its glass groups out at their natural width, centred, and does not shrink them: at the
    /// default symbol scale the seven items are 419 points wide, wider than a 402-point phone, and the first and
    /// last groups were cut at the screen's edges. At the medium scale they are 390.
    private static func symbol(_ name: String) -> UIImage? {
      UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(scale: .medium))
    }

    private static func item(_ label: String, _ name: String, _ act: @escaping () -> Void) -> UIBarButtonItem {
      let made = UIBarButtonItem(primaryAction: UIAction(title: label, image: symbol(name)) { _ in act() })
      made.accessibilityLabel = label
      return made
    }

    /// Aa is a menu and nothing else: a tap opens it. Off until a line with a style is shown (Ruling 4).
    private static func lineStyleItem() -> UIBarButtonItem {
      let made = UIBarButtonItem(title: "Line style", image: symbol("textformat"), primaryAction: nil, menu: nil)
      made.accessibilityLabel = "Line style"
      made.isEnabled = false
      return made
    }
  }
#endif
