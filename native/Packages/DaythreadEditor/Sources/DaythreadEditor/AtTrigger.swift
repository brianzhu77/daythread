import Foundation

/// Where a change he made opens the `@` list (Ruling 1), and where a composition's end opens it again (Ruling 11).
///
/// The web's `maybeOpenLinkList` and `reopenDateListAfterComposition` (`page-editor.tsx:1704-1748`), read in UTF-16
/// units as JavaScript reads the line's words.
enum AtTrigger {
  /// The UTF-16 offset of the `@` or `＠` in `words`, or nil; as `SlashTrigger.trigger`, with the web's rule on the unit
  /// before it.
  static func trigger(inserted: String, at start: Int, endsComposition: Bool, words: String, caret: NSRange) -> Int? {
    // A word autocorrected in the same change as the `@` is not his typed `@`.
    guard endsComposition ? inserted.last.map(isAt) == true : inserted == "@" || inserted == "＠" else { return nil }
    guard caret.length == 0, caret.location == start + inserted.utf16.count else { return nil }
    let offset = caret.location - 1
    let units = words as NSString
    guard offset >= 0, offset < units.length, isAt(units.character(at: offset)) else { return nil }
    // Never inside an email, a handle or a price (`a@b.com`, `x@y`, `$5@3`): one unit before it, as the web's
    // two-unit `textBetween` reads it, so a chip's U+FFFC or an emoji's low surrogate opens it.
    if offset > 0, isWordUnit(units.character(at: offset - 1)) { return nil }
    return offset
  }

  /// After a composition: the `@`'s offset and the query when the words before `caret` end in the web's `@word`
  /// (`(?:^|[^A-Za-z0-9._%+\-@＠])([@＠])([^@＠￼\n]{1,24})$`).
  static func reopening(words: String, caret: Int) -> (trigger: Int, query: String)? {
    let units = words as NSString
    guard caret > 0, caret <= units.length else { return nil }
    // The query holds no `@`: the `@` is the last one before the caret, at most 24 units back.
    var at = caret - 1
    while true {
      guard at >= 0, caret - 1 - at <= maxQuery else { return nil }
      let unit = units.character(at: at)
      if isAt(unit) { break }
      if unit == objectReplacement || unit == lineFeed { return nil }
      at -= 1
    }
    let length = caret - at - 1
    guard length >= 1 else { return nil }
    if at > 0, isWordUnit(units.character(at: at - 1)) { return nil }
    return (at, units.substring(with: NSRange(location: at + 1, length: length)))
  }

  private static let maxQuery = 24
  private static let objectReplacement: unichar = 0xFFFC
  private static let lineFeed: unichar = 0x0A

  private static func isAt(_ character: Character) -> Bool {
    character == "@" || character == "＠"
  }

  /// `@` or `＠`, one UTF-16 unit.
  static func isAt(_ unit: unichar) -> Bool {
    unit == 0x40 || unit == 0xFF20
  }

  /// `[A-Za-z0-9._%+\-@＠]`.
  private static func isWordUnit(_ unit: unichar) -> Bool {
    switch unit {
    case 0x41...0x5A, 0x61...0x7A, 0x30...0x39: true
    case 0x2E, 0x5F, 0x25, 0x2B, 0x2D: true
    default: isAt(unit)
    }
  }
}
