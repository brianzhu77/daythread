import Foundation
import Testing

@testable import DaythreadEditor

/// Where a change he made opens the `@` list (Ruling 1): one change whose words are exactly `@` or `＠`, or a
/// composition ending in one, the caret right after it, and the unit before it no word character of the web's; and
/// where a composition's end opens it again over the web's `@word` (Ruling 11).
@Suite struct AtTriggerTests {
  /// `inserted` went in at `start` of `words` (the line after the change); the caret is at `caret`, `length` long.
  private func opening(
    _ inserted: String, at start: Int, endsComposition: Bool = false, in words: String, caret: Int, length: Int = 0
  ) -> Int? {
    AtTrigger.trigger(
      inserted: inserted, at: start, endsComposition: endsComposition, words: words,
      caret: NSRange(location: caret, length: length))
  }

  /// `@` typed as the last change of `words`, the caret right after it.
  private func typedLast(_ words: String, _ at: String = "@") -> Int? {
    let length = (words as NSString).length
    return opening(at, at: length - 1, in: words, caret: length)
  }

  @Test func a_typed_at_at_the_start() {
    #expect(opening("@", at: 0, in: "@", caret: 1) == 0)
  }

  @Test func a_full_width_at() {
    #expect(opening("＠", at: 0, in: "＠", caret: 1) == 0)
  }

  /// Review Focus 2: the web's rule on the unit before it (`page-editor.tsx:1715`).
  @Test func only_after_a_non_word_character() {
    #expect(opening("@", at: 5, in: "Call @", caret: 6) == 5)
    for words in ["Call@", "a.@", "x_@", "5%@", "a+@", "a-@", "@@", "＠@"] {
      #expect(typedLast(words) == nil, "\(words)")
    }
    #expect(typedLast("(@") == 1)
    #expect(typedLast("你@") == 1)
    #expect(typedLast("\u{FFFC}@") == 1, "a chip before it is not a word character")
    // A low surrogate is the unit before it: no word character.
    #expect(typedLast("🙂@") == 2)
  }

  @Test func a_composition_ending_in_an_at() {
    #expect(opening("你@", at: 0, endsComposition: true, in: "你@", caret: 2) == 1)
    #expect(opening("@你", at: 0, endsComposition: true, in: "@你", caret: 2) == nil)
  }

  @Test func an_autocorrected_word_opens_nothing() {
    #expect(opening("x@", at: 0, in: "x@", caret: 2) == nil)
  }

  @Test func a_selection_or_a_caret_elsewhere_opens_nothing() {
    #expect(opening("@", at: 0, in: "@a", caret: 1, length: 1) == nil)
    #expect(opening("@", at: 0, in: "@", caret: 0) == nil)
  }

  /// Ruling 11: `(?:^|[^A-Za-z0-9._%+\-@＠])([@＠])([^@＠￼\n]{1,24})$` on the words before the caret.
  @Test func reopening_reads_the_web_s_word() {
    func reopened(_ words: String, caret: Int? = nil) -> [String]? {
      AtTrigger.reopening(words: words, caret: caret ?? (words as NSString).length).map { ["\($0.trigger)", $0.query] }
    }
    #expect(reopened("@明天", caret: 3) == ["0", "明天"])
    #expect(reopened("Call ＠12月", caret: 9) == ["5", "12月"])
    #expect(reopened("a@明天") == nil)
    #expect(reopened("@") == nil, "one unit at least")
    #expect(reopened("@" + String(repeating: "x", count: 24)) == ["0", String(repeating: "x", count: 24)])
    #expect(reopened("@" + String(repeating: "x", count: 25)) == nil, "a query of 25 units")
    // The web's expression finds no match here: the second `@` follows a word character, and the query after the
    // first may hold no `@` (measured with node; the brief's `(2, b)` is not the web's).
    #expect(reopened("@a@b") == nil)
    #expect(reopened("x @a@b") == nil)
    #expect(reopened("@a @b") == ["3", "b"])
    #expect(reopened("@明\u{FFFC}") == nil)
    #expect(reopened("@明\n天") == nil)
    #expect(reopened("@明天 later", caret: 3) == ["0", "明天"], "only the words before the caret")
  }
}
