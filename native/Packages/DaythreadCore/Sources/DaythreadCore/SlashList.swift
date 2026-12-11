import Foundation

/// The `/` list's items the app makes (D79), in the web's order with its words (`src/domain/slash-items.ts`).
public enum SlashList {
  public struct Item: Hashable, Sendable {
    public let title: String
    public let aliases: [String]
    /// What a pick makes: `.todo` for Task, `.numbered(start: nil)`, `.divider` for Separator.
    public let kind: NewBlock.Kind
  }

  /// The nine, in order.
  public static let all: [Item] = [
    Item(title: "Task", aliases: ["todo", "task", "任务"], kind: .todo),
    Item(title: "Bullet List", aliases: ["ul", "li", "list", "bulletlist", "bullet list"], kind: .bullet),
    Item(title: "Heading 2", aliases: ["h2", "heading2", "subheading"], kind: .heading(level: 2)),
    Item(title: "Heading 1", aliases: ["h", "heading1", "h1"], kind: .heading(level: 1)),
    Item(title: "Heading 3", aliases: ["h3", "heading3", "subheading"], kind: .heading(level: 3)),
    Item(title: "Quote", aliases: ["quotation", "blockquote", "bq"], kind: .quote),
    Item(
      title: "Numbered List", aliases: ["ol", "li", "list", "numberedlist", "numbered list"],
      kind: .numbered(start: nil)),
    Item(title: "Body", aliases: ["p", "paragraph", "body", "text", "正文"], kind: .paragraph),
    Item(
      title: "Separator", aliases: ["divider", "hr", "line", "horizontal rule", "separator", "---", "分隔线"],
      kind: .divider),
  ]

  /// BlockNote's `filterSuggestionItems`: every item whose title or any alias, lowercased, holds `query` lowercased,
  /// compared by UTF-16 code units; all nine for `""`. The query is not trimmed.
  public static func items(query: String) -> [Item] {
    let wanted = query.lowercased() as NSString
    if wanted.length == 0 { return all }
    return all.filter { item in
      ([item.title] + item.aliases).contains { word in
        (word.lowercased() as NSString).range(of: wanted as String, options: .literal).location != NSNotFound
      }
    }
  }
}
