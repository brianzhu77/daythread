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

  /// How the phone's toolbar groups its items in glass capsules, by the window's width (Task 11, the controller's P16
  /// and P28). The same seven items, labels, symbols, actions and order in every layout from 368 points; below that,
  /// five (P28).
  ///
  /// The toolbar lays its capsules out at their natural width, centred, and never shrinks them (it keeps 8 points
  /// at each side while they fit). Measured at the default text size (the bar's cap), the widest reading of each over
  /// 320 to 402 points: four capsules 390, three 382.34, two 374, one 369.34, one with small symbols 360, five items
  /// in two capsules 270. A layout is taken when it leaves at least 4 points clear at each side; each merge of two
  /// capsules saves their 12-point gap and part of their padding. Neighbouring capsules merge from the left, so outdent
  /// stays with indent and undo with redo, and hide keyboard, which acts on the keyboard rather than the line, stays
  /// apart until one capsule. Below 368 points (a phone with Display Zoom: 320 and 347) the seven cannot be drawn
  /// whole by the toolbar's own means: one capsule at the small scale is 360 points with any symbol weight or size,
  /// item width or space between items (the system's buttons stay 38 points with their spacing), so Undo and Redo are
  /// left out there, the one case where items are (P28); the system's undo gestures and the hardware keys remain.
  enum BarLayout: CaseIterable {
    /// `[Aa +] [outdent indent] [undo redo] [hide keyboard]`.
    case fourCapsules
    /// `[Aa + outdent indent] [undo redo] [hide keyboard]`.
    case threeCapsules
    /// `[Aa + outdent indent undo redo] [hide keyboard]`.
    case twoCapsules
    /// The seven in one capsule.
    case oneCapsule
    /// The seven in one capsule, at the small symbol scale.
    case oneSmallCapsule
    /// `[Aa + outdent indent] [hide keyboard]`: Undo and Redo left out (P28). Fits from 278 points, below every iOS 26
    /// window.
    case fiveItems

    /// The least clear space at each side of the window.
    static let clearance: CGFloat = 4

    /// The first layout, fewest merges first, that fits `width`; five items below them all.
    static func fitting(_ width: CGFloat) -> BarLayout {
      allCases.first { $0.naturalWidth + 2 * clearance <= width } ?? .fiveItems
    }

    /// The capsules' widths laid end to end, gaps included (measured).
    var naturalWidth: CGFloat {
      switch self {
      case .fourCapsules: 390
      case .threeCapsules: 382.34
      case .twoCapsules: 374
      case .oneCapsule: 369.34
      case .oneSmallCapsule: 360
      case .fiveItems: 270
      }
    }

    /// The items' places (0 Aa … 6 hide keyboard) in each capsule; a place in none is left out.
    var capsules: [Range<Int>] {
      switch self {
      case .fourCapsules: [0..<2, 2..<4, 4..<6, 6..<7]
      case .threeCapsules: [0..<4, 4..<6, 6..<7]
      case .twoCapsules: [0..<6, 6..<7]
      case .oneCapsule, .oneSmallCapsule: [0..<7]
      case .fiveItems: [0..<4, 6..<7]
      }
    }

    var scale: UIImage.SymbolScale { self == .oneSmallCapsule ? .small : .medium }
  }

  /// The bar's container: tells the bar when it is laid out in a window at a width it was not laid out at before. It
  /// is made 320 points wide; outside a window that width is not the keyboard's, so nothing is chosen for it (on the
  /// screen the keyboard first lays it out in its window at the window's width, measured in Task 11's fix round 1).
  private final class BarAccessory: UIView {
    var widthChanged: ((CGFloat) -> Void)?
    private var laidOutWidth: CGFloat?

    override func layoutSubviews() {
      if window != nil, bounds.width != laidOutWidth {
        laidOutWidth = bounds.width
        widthChanged?(bounds.width)
      }
      super.layoutSubviews()
    }
  }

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
    ///
    /// The bar keeps the default text size at every size (`maximumContentSizeCategory`): at the larger sizes the
    /// system's items grow (to 415 points at XXL and above), wider than a phone, and the system's own large-content
    /// viewer enlarges an item on a long press there, the cap in place (measured on the screen, Task 11). It chooses
    /// the toolbar's layout from its own width, which the keyboard sets to the window's.
    var accessory: UIView {
      if let madeAccessory { return madeAccessory }
      let bar = toolbar
      // The keyboard gives its accessory the keyboard's width and keeps the accessory's own height.
      let made = BarAccessory(frame: CGRect(x: 0, y: 0, width: 320, height: bar.frame.height))
      made.autoresizingMask = .flexibleWidth
      made.maximumContentSizeCategory = .large
      made.widthChanged = { [weak self] width in self?.chooseLayout(for: width) }
      bar.frame = made.bounds
      bar.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      made.addSubview(bar)
      madeAccessory = made
      return made
    }

    /// The phone's toolbar, made when first asked, in the layout chosen last.
    var toolbar: UIToolbar {
      if let madeToolbar { return madeToolbar }
      let made = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
      made.items = toolbarItems(layout)
      made.sizeToFit()
      madeToolbar = made
      return made
    }

    /// How the toolbar groups its items now.
    private(set) var layout = BarLayout.fourCapsules
    /// How many times a layout was chosen (a width the accessory had not been laid out at): never per keystroke.
    private(set) var layoutChoices = 0

    /// The layout for `width`, set on the toolbar only when it differs from the one shown.
    private func chooseLayout(for width: CGFloat) {
      layoutChoices += 1
      let chosen = BarLayout.fitting(width)
      guard chosen != layout else { return }
      if chosen.scale != layout.scale {
        for (item, name) in phoneSymbols { item.image = Self.symbol(name, scale: chosen.scale) }
      }
      layout = chosen
      madeToolbar?.items = toolbarItems(chosen)
    }

    /// The seven items in their order, a flexible space between capsules: items with no space between them share
    /// one glass capsule.
    private func toolbarItems(_ layout: BarLayout) -> [UIBarButtonItem] {
      let seven = phoneSymbols.map(\.item)
      return layout.capsules.enumerated().flatMap { index, capsule in
        (index == 0 ? [] : [UIBarButtonItem.flexibleSpace()]) + seven[capsule]
      }
    }

    /// The phone's items in the bar's order, each with its symbol's name.
    private var phoneSymbols: [(item: UIBarButtonItem, name: String)] {
      [
        (lineStyleItem, "textformat"), (insertItem, "plus"), (outdentItem, "decrease.indent"),
        (indentItem, "increase.indent"), (undoItem, "arrow.uturn.backward"), (redoItem, "arrow.uturn.forward"),
        (hideKeyboardItem, "keyboard.chevron.compact.down"),
      ]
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
    /// last groups were cut at the screen's edges. At the medium scale they are 390; the small scale is taken only
    /// where one capsule at the medium does not fit (`BarLayout`).
    private static func symbol(_ name: String, scale: UIImage.SymbolScale = .medium) -> UIImage? {
      UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(scale: scale))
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
