import Foundation

/// Where a change he made opens the `/` list (Correction 4).
///
/// The web opens its menu from the input itself (BlockNote's `SuggestionMenu.ts`, `handleTextInput`), not from the
/// characters before the caret: so does the app, from the change `absorb` just gave the page.
enum SlashTrigger {
  /// The UTF-16 offset of the `/` in `words` (the line's words after the change), or nil. `inserted` went in at
  /// `start`; `caret` is the selection after it. Typed: `inserted` is exactly "/". Ending a composition: `inserted`'s
  /// last character is "/". Either way `caret` is empty and right after `inserted`, and `words` holds "/" just before it.
  static func trigger(inserted: String, at start: Int, endsComposition: Bool, words: String, caret: NSRange) -> Int? {
    // A full-width `／` is not the web's trigger (Ruling 7); nor is a word autocorrected in the same change.
    guard endsComposition ? inserted.last == "/" : inserted == "/" else { return nil }
    guard caret.length == 0, caret.location == start + inserted.utf16.count else { return nil }
    let offset = caret.location - 1
    let units = words as NSString
    guard offset >= 0, offset < units.length, units.character(at: offset) == 0x2F else { return nil }
    return offset
  }
}
