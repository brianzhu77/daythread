/// A text style toggled over a selection of a line (D89), as the web's editor does it.
extension EditablePage {
  /// The toggle in a line of the page: false, the page unchanged, when the page is unreadable, the block is not one
  /// of its lines, or nothing changed; else the line's content is the toggled words and the page is changed.
  public mutating func toggleStyle(_ style: InlineStyle, of block: String, in range: Range<Int>) -> Bool {
    guard isReadable, let path = editablePath(of: block) else { return false }
    var words = InlineContent(self[path].content)
    guard words.toggle(style, in: range) else { return false }
    self[path].content = words.json
    markChanged()
    return true
  }
}
