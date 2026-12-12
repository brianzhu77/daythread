/// The web's eight line styles (`page-editor.tsx:196-200`), in its order.
public enum LineStyle: String, CaseIterable, Sendable {
  case body, heading1, heading2, heading3, bullet, numbered, todo, quote

  /// "Body", "Heading 1", "Heading 2", "Heading 3", "Bullet", "Numbered", "To-do", "Quote".
  public var title: String {
    switch self {
    case .body: "Body"
    case .heading1: "Heading 1"
    case .heading2: "Heading 2"
    case .heading3: "Heading 3"
    case .bullet: "Bullet"
    case .numbered: "Numbered"
    case .todo: "To-do"
    case .quote: "Quote"
    }
  }

  /// .paragraph, .heading(level: 1...3), .bullet, .numbered(start: nil), .todo, .quote.
  public var kind: NewBlock.Kind {
    switch self {
    case .body: .paragraph
    case .heading1: .heading(level: 1)
    case .heading2: .heading(level: 2)
    case .heading3: .heading(level: 3)
    case .bullet: .bullet
    case .numbered: .numbered(start: nil)
    case .todo: .todo
    case .quote: .quote
    }
  }
}

extension EditablePage {
  /// The web's `styleOf`: a heading by its level clamped to 3, a task as To-do, nil for any other type or block.
  public func lineStyle(of block: String) -> LineStyle? {
    guard let path = editablePath(of: block) else { return nil }
    let found = self[path]
    switch found.type {
    case "paragraph": return .body
    case "heading":
      // Clamped to 1...3 as the web's `styleOf` reads a level Aa does not offer; a missing level reads as 1.
      let level = found.props["level"]?.intValue ?? 1
      return [.heading1, .heading2, .heading3][min(3, max(1, level)) - 1]
    case "bulletListItem": return .bullet
    case "numberedListItem": return .numbered
    case "task": return .todo
    case "quote": return .quote
    default: return nil
    }
  }
}
