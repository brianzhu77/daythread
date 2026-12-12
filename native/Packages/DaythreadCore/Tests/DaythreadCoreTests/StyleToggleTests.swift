import Testing

@testable import DaythreadCore

/// A style toggled in a line of a page, and the ranges the shared cases do not hold.
@Suite struct StyleToggleTests {
  private static let todoProps = #"{"taskId":"editor-task:t","role":"plan","planDate":"2026-11-26"}"#
  private static let chipJSON = #"{"type":"dateMention","props":{"eventId":"e1","date":"2026-11-27","time":""}}"#
  private static let bold = #"{"bold":true}"#

  /// The words written, and what `runs` (the raw `content` array's items) writes, both through the Core's writer.
  private static func written(_ words: InlineContent, _ runs: [String]) throws -> (String?, String) {
    let wanted = try JSON.parse("[\(runs.joined(separator: ","))]")
    return (words.json.map(JSON.write), JSON.write(wanted))
  }

  @Test func a_toggle_changes_the_page_once() {
    let other = Lines.line("q", "other words")
    var page = Lines.editable(Lines.document(Lines.line("p", "plain words"), other))

    #expect(page.toggleStyle(.bold, of: "p", in: 0..<5))

    #expect(
      Lines.written("p", in: page)
        == Lines.block("p", words: [Lines.run("plain", styles: Self.bold), Lines.run(" words")]))
    #expect(Lines.written("q", in: page) == other)
    #expect(page.document.contains(#"{"type":"text","text":"plain","styles":{"bold":true}}"#))
  }

  @Test func a_toggle_in_a_to_do_s_words_is_allowed() {
    var page = Lines.editable(Lines.document(Lines.line("t", "task", props: Self.todoProps, "Pay rent")))

    #expect(page.toggleStyle(.italic, of: "t", in: 0..<3))

    #expect(
      Lines.written("t", in: page)
        == Lines.block(
          "t", "task", props: Self.todoProps,
          words: [Lines.run("Pay", styles: #"{"italic":true}"#), Lines.run(" rent")]))
  }

  @Test func nothing_changes_where_the_page_refuses() {
    var unreadable = Lines.editable("not json")
    #expect(!unreadable.toggleStyle(.bold, of: "p", in: 0..<4))
    #expect(unreadable.document == "not json")

    let stored = Lines.document(Lines.line("p", "plain words"))
    var page = Lines.editable(stored)
    #expect(!page.toggleStyle(.bold, of: "missing", in: 0..<4))
    #expect(!page.toggleStyle(.bold, of: "p", in: 2..<2))
    #expect(page.document == stored)
  }

  @Test func a_range_inside_a_pair_takes_the_whole_character() throws {
    var words = InlineContent(.string("a😀b"))

    #expect(words.toggle(.bold, in: 2..<3))

    let (got, wanted) = try Self.written(words, [Lines.run("a"), Lines.run("😀", styles: Self.bold), Lines.run("b")])
    #expect(got == wanted)
  }

  @Test func a_range_that_begins_after_a_chip() throws {
    var words = InlineContent(try JSON.parse("[\(Lines.run("a ")),\(Self.chipJSON),\(Lines.run(" b"))]"))

    #expect(words.toggle(.bold, in: 3..<5))

    let (got, wanted) = try Self.written(words, [Lines.run("a "), Self.chipJSON, Lines.run(" b", styles: Self.bold)])
    #expect(got == wanted)
  }

  @Test func a_range_that_begins_after_an_emoji() throws {
    var words = InlineContent(.string("a😀b"))

    #expect(words.toggle(.bold, in: 3..<4))

    let (got, wanted) = try Self.written(words, [Lines.run("a😀"), Lines.run("b", styles: Self.bold)])
    #expect(got == wanted)
  }
}
