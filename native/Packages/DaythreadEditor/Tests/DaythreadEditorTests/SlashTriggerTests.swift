import Foundation
import Testing

@testable import DaythreadEditor

/// Where a change he made opens the `/` list (Correction 4): one change whose words are exactly `/`, or a composition
/// ending in `/`, the caret right after it.
@Suite struct SlashTriggerTests {
  /// `inserted` went in at `start` of `words` (the line after the change); the caret is at `caret`, `length` long.
  private func opening(
    _ inserted: String, at start: Int, endsComposition: Bool = false, in words: String, caret: Int, length: Int = 0
  ) -> Int? {
    SlashTrigger.trigger(
      inserted: inserted, at: start, endsComposition: endsComposition, words: words,
      caret: NSRange(location: caret, length: length))
  }

  @Test func a_typed_slash_at_the_start() {
    #expect(opening("/", at: 0, in: "/", caret: 1) == 0)
  }

  @Test func a_typed_slash_after_words() {
    #expect(opening("/", at: 5, in: "Call /", caret: 6) == 5)
  }

  @Test func a_typed_slash_inside_a_word() {
    #expect(opening("/", at: 1, in: "a/b", caret: 2) == 1)
  }

  @Test func other_words_open_nothing() {
    #expect(opening("a", at: 0, in: "a", caret: 1) == nil)
    #expect(opening("//", at: 0, in: "//", caret: 2) == nil)
    // An autocorrected word in the same change as the `/` (Ruling 7).
    #expect(opening("x/", at: 0, in: "x/", caret: 2) == nil)
    // The full-width slash is not the web's trigger.
    #expect(opening("／", at: 0, in: "／", caret: 1) == nil)
  }

  @Test func a_composition_ending_in_a_slash() {
    #expect(opening("你/", at: 0, endsComposition: true, in: "你/", caret: 2) == 1)
    #expect(opening("你", at: 0, endsComposition: true, in: "你", caret: 1) == nil)
  }

  @Test func a_selection_or_a_caret_elsewhere_opens_nothing() {
    #expect(opening("/", at: 0, in: "/a", caret: 1, length: 1) == nil)
    #expect(opening("/", at: 0, in: "/", caret: 0) == nil)
  }
}
