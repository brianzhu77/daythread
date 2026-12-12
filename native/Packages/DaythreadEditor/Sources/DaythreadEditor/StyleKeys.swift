#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// A style's hardware key: its input and modifiers, and whether the Mac keeps it.
  public struct StyleKey: Equatable {
    public let input: String
    public let modifiers: UIKeyModifierFlags
    /// Whether the Mac's Format menu item carries the key (D99): only where Catalyst's default menus leave it free.
    public let keptOnMac: Bool
  }

  /// The keys of the text styles (BlockNote's) and of the line styles (Ruling 12, Correction 2), the actions they call,
  /// and what the Mac keeps of them. One set of actions on `LineTextView` serves the line's own key commands, the
  /// system's B/I/U keys and the Mac's items (Ruling 15).
  ///
  /// What the Mac keeps was measured (Task 5, Step 1 (a)): Catalyst's default menus bind ⌘B, ⌘I and ⌘U to the system's
  /// `toggleBoldface:`, `toggleItalics:` and `toggleUnderline:` (so the Mac's items carry them), ⇧⌘S to Duplicate and ⌘E
  /// to Use Selection for Find (so strike and code have no key there), and leave ⌥⌘0 to ⌥⌘3, ⇧⌘7 to ⇧⌘9 and ⌥⌘Q free.
  public enum StyleKeys {
    public static func key(_ style: InlineStyle) -> StyleKey {
      switch style {
      case .bold: StyleKey(input: "b", modifiers: .command, keptOnMac: true)
      case .italic: StyleKey(input: "i", modifiers: .command, keptOnMac: true)
      case .underline: StyleKey(input: "u", modifiers: .command, keptOnMac: true)
      case .strike: StyleKey(input: "s", modifiers: [.shift, .command], keptOnMac: false)
      case .code: StyleKey(input: "e", modifiers: .command, keptOnMac: false)
      }
    }

    public static func key(_ style: LineStyle) -> StyleKey {
      switch style {
      case .body: StyleKey(input: "0", modifiers: [.alternate, .command], keptOnMac: true)
      case .heading1: StyleKey(input: "1", modifiers: [.alternate, .command], keptOnMac: true)
      case .heading2: StyleKey(input: "2", modifiers: [.alternate, .command], keptOnMac: true)
      case .heading3: StyleKey(input: "3", modifiers: [.alternate, .command], keptOnMac: true)
      case .numbered: StyleKey(input: "7", modifiers: [.shift, .command], keptOnMac: true)
      case .bullet: StyleKey(input: "8", modifiers: [.shift, .command], keptOnMac: true)
      case .todo: StyleKey(input: "9", modifiers: [.shift, .command], keptOnMac: true)
      case .quote: StyleKey(input: "q", modifiers: [.alternate, .command], keptOnMac: true)
      }
    }

    /// The action a text style's key, item or edit-menu item calls on the line.
    public static func action(_ style: InlineStyle) -> Selector {
      switch style {
      case .bold: #selector(UIResponderStandardEditActions.toggleBoldface(_:))
      case .italic: #selector(UIResponderStandardEditActions.toggleItalics(_:))
      case .underline: #selector(UIResponderStandardEditActions.toggleUnderline(_:))
      case .strike: #selector(LineTextView.toggleStrike(_:))
      case .code: #selector(LineTextView.toggleCode(_:))
      }
    }

    /// The action of every line style's key and item; the command's `propertyList` is the style's `rawValue`.
    public static var setLineStyle: Selector { #selector(LineTextView.setLineStyle(_:)) }

    /// Whether the line binds the text style's key itself. Bold, italic and underline are the system's keys, which
    /// reach the line's overridden actions (measured on the iPhone, Step 1 (b)), so the line adds none for them.
    static func lineBindsKey(_ style: InlineStyle) -> Bool {
      switch style {
      case .bold, .italic, .underline: false
      case .strike, .code: true
      }
    }
  }
#endif
