/// A date row picked in the `@` list: `@query` in a line replaced by the chip and the words after it.
extension EditablePage {
  /// Whether `range` in `block` is `@query` in a line the page edits (a to-do included).
  public func canMakeDateChip(in block: String, replacing range: Range<Int>) -> Bool {
    guard isReadable, let path = editablePath(of: block) else { return false }
    return InlineContent(self[path].content).holdsAtQuery(range)
  }

  /// The chip made in `block`; the caret after it and its words. Nil, the page unchanged, when refused.
  public mutating func makeDateChip(
    in block: String, replacing range: Range<Int>, reading: DateReading, eventId: String
  ) -> Caret? {
    guard isReadable, let path = editablePath(of: block) else { return nil }
    var words = InlineContent(self[path].content)
    guard let offset = words.makeDateChip(replacing: range, reading: reading, eventId: eventId) else { return nil }
    self[path].content = words.json
    markChanged()
    return Caret(block: block, offset: offset)
  }
}
