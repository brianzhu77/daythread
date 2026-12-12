/// A text style the web's editor toggles over a selection (BlockNote's default styles that take `true`).
public enum InlineStyle: String, CaseIterable, Sendable {
  case bold, italic, underline, strike, code

  /// BlockNote's `en` tooltip: "Bold", "Italic", "Underline", "Strike", "Code".
  public var title: String {
    switch self {
    case .bold: "Bold"
    case .italic: "Italic"
    case .underline: "Underline"
    case .strike: "Strike"
    case .code: "Code"
    }
  }
}
