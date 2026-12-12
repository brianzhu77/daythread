#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// The Mac's Format menu (Ruling 13): the system's Font and Text submenus set attributes the page never sees (D89),
  /// so its children are replaced by two inline groups, the eight line styles then the five text styles. Each item
  /// calls the line's own action (Ruling 15) through the responder chain, and carries its key where the Mac keeps it
  /// (`StyleKeys`); the line's own style is checked by the line's `validate(_:)`, as in Aa.
  public enum FormatMenu {
    private static let lineStyles = UIMenu.Identifier("app.daythread.format.line-styles")
    private static let textStyles = UIMenu.Identifier("app.daythread.format.text-styles")

    /// Two inline groups: the eight line styles (`setLineStyle(_:)`, `propertyList` the style's rawValue), then the
    /// five text styles (Bold, Italic and Underline the system's selectors, so ⌘B, ⌘I and ⌘U keep working).
    public static func groups() -> [UIMenuElement] {
      [
        UIMenu(
          identifier: lineStyles, options: .displayInline,
          children: LineStyle.allCases.map { style in
            item(
              title: style.title, action: StyleKeys.setLineStyle, key: StyleKeys.key(style),
              propertyList: style.rawValue)
          }),
        UIMenu(
          identifier: textStyles, options: .displayInline,
          children: InlineStyle.allCases.map { style in
            item(title: style.title, action: StyleKeys.action(style), key: StyleKeys.key(style), propertyList: nil)
          }),
      ]
    }

    /// Replaces the Format menu's children with `groups()` (Ruling 13).
    public static func build(into builder: UIMenuBuilder) {
      builder.replaceChildren(ofMenu: .format) { _ in groups() }
    }

    /// A key command where the Mac keeps the key, else a plain command: a key the system binds elsewhere (⇧⌘S,
    /// ⌘E) stays the system's.
    private static func item(title: String, action: Selector, key: StyleKey, propertyList: String?) -> UICommand {
      guard key.keptOnMac else { return UICommand(title: title, action: action, propertyList: propertyList) }
      return UIKeyCommand(
        title: title, action: action, input: key.input, modifierFlags: key.modifiers, propertyList: propertyList)
    }
  }
#endif
