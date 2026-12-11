import Testing

@testable import DaythreadCore

/// A token put in a line's words with plain words after it (`InlineContent.insertToken`), and the chip made only over
/// `@query`.
@Suite struct InsertTokenTests {
  private static let token: JSONValue = .object([
    "type": .string("dateMention"), "props": .object(["eventId": .string("e1")]),
  ])
  private static let tokenJSON = #"{"type":"dateMention","props":{"eventId":"e1"}}"#
  private static let other = #"{"type":"pageMention","props":{"pageId":"p2"}}"#

  private func words(_ text: String) throws -> InlineContent { InlineContent(try JSON.parse(text)) }

  private func written(_ content: InlineContent) -> String { content.json.map(JSON.write) ?? "absent" }

  private func run(_ text: String, styles: String = "{}") -> String { Lines.run(text, styles: styles) }

  @Test func a_token_in_an_empty_line() throws {
    var line = try words("[]")

    let caret = line.insertToken(Self.token, replacing: 0..<0, followedBy: " ")

    #expect(caret == 2)
    #expect(written(line) == "[\(Self.tokenJSON),\(run(" "))]")
  }

  @Test func a_token_between_two_tokens() throws {
    var line = try words("[\(Self.other),\(Self.other)]")

    let caret = line.insertToken(Self.token, replacing: 1..<1, followedBy: " ")

    #expect(caret == 3)
    #expect(written(line) == "[\(Self.other),\(Self.tokenJSON),\(run(" ")),\(Self.other)]")
  }

  @Test func a_token_after_a_surrogate_pair() throws {
    var exact = try words("[\(run("😀x"))]")
    var inside = try words("[\(run("😀x"))]")

    let exactCaret = exact.insertToken(Self.token, replacing: 2..<3, followedBy: " ")
    // An offset inside the pair moves to the character's start, as `replace` moves it.
    let insideCaret = inside.insertToken(Self.token, replacing: 1..<1, followedBy: " ")

    #expect(exactCaret == 4)
    #expect(written(exact) == "[\(run("😀")),\(Self.tokenJSON),\(run(" "))]")
    #expect(insideCaret == 2)
    #expect(written(inside) == "[\(Self.tokenJSON),\(run(" 😀x"))]")
  }

  @Test func a_token_with_no_text_after() throws {
    var line = try words("[\(run("ab", styles: #"{"bold":true}"#))]")

    let caret = line.insertToken(Self.token, replacing: 1..<1, followedBy: "")

    #expect(caret == 2)
    let bold = #"{"bold":true}"#
    #expect(written(line) == "[\(run("a", styles: bold)),\(Self.tokenJSON),\(run("b", styles: bold))]")
  }

  @Test func a_range_not_at_an_at_makes_nothing() throws {
    let original = "[\(run("Call x"))]"
    var line = try words(original)
    let friday = DateReading(date: LocalDate("2026-11-27")!, time: nil, used: 1)

    let caret = line.makeDateChip(replacing: 5..<6, reading: friday, eventId: "e1")

    #expect(caret == nil)
    #expect(written(line) == original)
  }

  /// A query whose end cuts a character in two (half of `😀`) is no `@query` of his words: the reading's rest would be
  /// half a character, while the token would take the whole of it.
  @Test func a_range_ending_inside_a_surrogate_pair_makes_nothing() throws {
    let original = "[\(run("@😀x"))]"
    var line = try words(original)
    let today = DateReading(date: LocalDate("2026-11-26")!, time: nil, used: 0)

    let caret = line.makeDateChip(replacing: 0..<2, reading: today, eventId: "e1")

    #expect(caret == nil)
    #expect(written(line) == original)
  }

  @Test func a_full_width_at_makes_a_chip() throws {
    var line = try words("[\(run("＠明天"))]")
    let tomorrow = DateReading(date: LocalDate("2026-11-27")!, time: nil, used: 2)

    let caret = line.makeDateChip(replacing: 0..<3, reading: tomorrow, eventId: "e1")

    #expect(caret == 2)
    #expect(
      written(line)
        == "[\(JSON.write(DateChip.make(date: LocalDate("2026-11-27")!, time: nil, eventId: "e1"))),\(run(" "))]")
  }
}
