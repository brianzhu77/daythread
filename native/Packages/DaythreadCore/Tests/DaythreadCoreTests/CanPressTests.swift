import Testing

@testable import DaythreadCore

/// The page's answer to whether Tab or Shift-Tab would do something, asked by the bar's indent and outdent without
/// changing the page (design §19.7, Correction 3).
@Suite struct CanPressTests {
  private typealias Caret = EditablePage.Caret

  /// A heading, a line under it, a first bullet, a second bullet and a bullet nested under the second.
  private static let document = Lines.document(
    Lines.line("h", "heading", props: #"{"level":1}"#, "Title"),
    Lines.line("u", "Under the title"),
    Lines.line("b1", "bulletListItem", "First"),
    Lines.line("b2", "bulletListItem", "Second", children: [Lines.line("b3", "bulletListItem", "Nested")]))

  private static let blocks = ["h", "u", "b1", "b2", "b3"]

  @Test func can_press_answers_as_press_does() {
    for block in Self.blocks {
      for key in [EditablePage.Key.tab, .shiftTab] {
        let page = Lines.editable(Self.document)
        var copy = page
        let caret = Caret(block: block, offset: 0)

        let answer = page.canPress(key, at: caret)

        #expect(answer == (copy.press(key, at: caret) != nil), "\(block) \(key)")
        #expect(page.document == Self.document, "\(block) \(key)")
      }
    }
    // The page holds both answers, so the test is not true of an answer that is always the same.
    let page = Lines.editable(Self.document)
    #expect(page.canPress(.tab, at: Caret(block: "b2", offset: 0)))
    #expect(!page.canPress(.tab, at: Caret(block: "u", offset: 0)))
    #expect(page.canPress(.shiftTab, at: Caret(block: "b3", offset: 0)))
    #expect(!page.canPress(.shiftTab, at: Caret(block: "b2", offset: 0)))
  }

  /// Guard of Correction 3: the bar reads Tab and Shift-Tab once per row, so neither may depend on the caret's offset.
  @Test func nesting_reads_no_offset() throws {
    let page = Lines.editable(Self.document)
    for block in Self.blocks {
      let words = try #require(page.content(of: block), "\(block)")
      for key in [EditablePage.Key.tab, .shiftTab] {
        let atStart = page.canPress(key, at: Caret(block: block, offset: 0))
        for offset in 0...words.plain.utf16.count {
          #expect(page.canPress(key, at: Caret(block: block, offset: offset)) == atStart, "\(block) \(key) \(offset)")
        }
      }
    }
  }
}
