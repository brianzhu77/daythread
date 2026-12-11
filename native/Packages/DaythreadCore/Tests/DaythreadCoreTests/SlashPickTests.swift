import Testing

@testable import DaythreadCore

/// A `/` item picked at the caret (BlockNote's `clearQuery`, then `insertOrUpdateBlockForSlashMenu` or
/// `insertSeparator`; design §19.5).
@Suite struct SlashPickTests {
  private typealias Caret = EditablePage.Caret

  private static let todoProps = #"{"taskId":"editor-task:t","role":"plan","planDate":"2026-11-26"}"#

  /// `a` is `/h2`, `b` is `Call /h2`, `e` an empty paragraph after them; `g` a bullet with nested `d` and `s`;
  /// `k` a top-level bullet `/h1` with a nested line; `t` a to-do `/h2`.
  private func world(_ blocks: String...) -> EditablePage {
    Lines.editable("[\(blocks.joined(separator: ","))]", pageDate: LocalDate("2026-11-26"))
  }

  private static let a = Lines.line("a", "/h2")
  private static let b = Lines.line("b", "Call /h2")
  private static let e = Lines.line("e", "")

  private func heading(_ level: Int) -> String {
    #"{"backgroundColor":"default","textColor":"default","textAlignment":"left","level":\#(level),"isToggleable":false}"#
  }

  @Test func picking_in_a_line_of_only_the_query_changes_the_line() {
    var page = world(Self.a, Self.b)

    let caret = page.pick(.heading(level: 2), in: "a", removing: 0..<3)

    #expect(caret == Caret(block: "a", offset: 0))
    #expect(Lines.outline(page) == ["a heading ''", "b paragraph 'Call /h2'"])
    #expect(Lines.written("a", in: page) == Lines.line("a", "heading", props: heading(2), ""))
  }

  @Test func a_pick_in_a_line_with_words_keeps_them_and_puts_the_line_after() {
    var page = world(Self.a, Self.b, Self.e)

    let caret = page.pick(.heading(level: 2), in: "b", removing: 5..<8)

    #expect(caret == Caret(block: "n1", offset: 0))
    #expect(Lines.outline(page) == ["a paragraph '/h2'", "b paragraph 'Call '", "n1 heading ''", "e paragraph ''"])
    #expect(Lines.written("n1", in: page) == Lines.line("n1", "heading", props: heading(2), ""))
  }

  @Test func a_task_replaces_an_empty_line_keeping_its_id() throws {
    var page = world(Self.a, Self.b)

    let caret = page.pick(.todo, in: "a", removing: 0..<3)

    #expect(caret == Caret(block: "a", offset: 0))
    let stored = try #require(Lines.find("a", in: page.blocks))
    #expect(stored.type == "task")
    #expect(stored.props["taskId"]?.stringValue == "editor-task:a")
    #expect(stored.props["role"]?.stringValue == "plan")
    #expect(stored.props["planDate"]?.stringValue == "2026-11-26")
    #expect(InlineContent(stored.content).isEmpty)
  }

  @Test func a_task_after_words_is_a_new_to_do() throws {
    var page = world(Self.b)

    let caret = page.pick(.todo, in: "b", removing: 5..<8)

    #expect(caret == Caret(block: "n1", offset: 0))
    #expect(Lines.outline(page) == ["b paragraph 'Call '", "n1 task ''"])
    let stored = try #require(Lines.find("n1", in: page.blocks))
    #expect(stored.props["taskId"]?.stringValue == "editor-task:n1")
  }

  @Test func the_kind_the_line_has_only_removes_the_query() {
    let document = Lines.document(Lines.line("a", "/p"))
    var page = Lines.editable(document)

    let caret = page.pick(.paragraph, in: "a", removing: 0..<2)

    #expect(caret == Caret(block: "a", offset: 0))
    #expect(Lines.outline(page) == ["a paragraph ''"])
    #expect(page.document != document)
  }

  @Test func a_separator_replaces_an_empty_line_and_the_caret_goes_below() {
    var page = world(Lines.line("a", "/sep"), Self.b)

    let caret = page.pick(.divider, in: "a", removing: 0..<4)

    #expect(caret == Caret(block: "n2", offset: 0))
    #expect(Lines.outline(page) == ["n1 divider ''", "n2 paragraph ''", "b paragraph 'Call /h2'"])

    var followed = world(Lines.line("a", "/sep"), Self.e)
    #expect(followed.pick(.divider, in: "a", removing: 0..<4) == Caret(block: "e", offset: 0))
    #expect(Lines.outline(followed) == ["n1 divider ''", "e paragraph ''"])
  }

  @Test func a_separator_replacing_an_empty_line_keeps_its_nested_lines() {
    var page = world(Lines.line("a", "/sep", children: [Lines.line("c", "Child")]), Self.b)

    _ = page.pick(.divider, in: "a", removing: 0..<4)

    #expect(Lines.outline(page) == ["n1 divider ''", "  c paragraph 'Child'", "n2 paragraph ''", "b paragraph 'Call /h2'"])
  }

  @Test func a_separator_after_words_goes_after_the_line() {
    var page = world(Lines.line("b", "Call /---"), Self.e)

    let caret = page.pick(.divider, in: "b", removing: 5..<9)

    #expect(caret == Caret(block: "e", offset: 0))
    #expect(Lines.outline(page) == ["b paragraph 'Call '", "n1 divider ''", "e paragraph ''"])
  }

  private var nestedWorld: EditablePage {
    world(
      Lines.line(
        "g", "bulletListItem", "Garden",
        children: [
          Lines.line("d", "bulletListItem", "/h1"),
          Lines.line("s", "bulletListItem", "Basil /h1"),
        ]),
      Lines.line("k", "bulletListItem", "/h1", children: [Lines.line("c", "Child")]),
      Lines.line("m", "bulletListItem", "Garden /h1", children: [Lines.line("c2", "Child")]))
  }

  @Test func a_heading_is_refused_in_a_nested_line() {
    var page = nestedWorld
    let document = page.document

    #expect(!page.canPick(.heading(level: 1), in: "d", removing: 0..<3))
    #expect(page.pick(.heading(level: 1), in: "d", removing: 0..<3) == nil)
    #expect(page.document == document)
    #expect(page.canPick(.quote, in: "d", removing: 0..<3))
  }

  @Test func a_heading_after_words_in_a_nested_line_is_refused() {
    let page = nestedWorld

    #expect(!page.canPick(.heading(level: 1), in: "s", removing: 6..<9))
    #expect(page.canPick(.bullet, in: "s", removing: 6..<9))
  }

  @Test func a_heading_replacing_a_line_with_nested_lines_is_refused_and_after_words_it_is_not() {
    var page = nestedWorld

    #expect(!page.canPick(.heading(level: 1), in: "k", removing: 0..<3))
    #expect(page.canPick(.heading(level: 1), in: "m", removing: 7..<10))

    let caret = page.pick(.heading(level: 1), in: "m", removing: 7..<10)
    #expect(caret == Caret(block: "n1", offset: 0))
    #expect(
      Lines.outline(page) == [
        "g bulletListItem 'Garden'", "  d bulletListItem '/h1'", "  s bulletListItem 'Basil /h1'",
        "k bulletListItem '/h1'", "  c paragraph 'Child'",
        "m bulletListItem 'Garden '", "  c2 paragraph 'Child'", "n1 heading ''",
      ])
  }

  @Test func a_nested_heading_that_is_the_kind_picked_only_loses_the_query() {
    let parent = Lines.line(
      "g", "bulletListItem", "Garden",
      children: [Lines.line("h", "heading", props: heading(1), "/h1")])
    var page = world(parent)
    let document = page.document

    #expect(page.canPick(.heading(level: 1), in: "h", removing: 0..<3))
    #expect(!page.canPick(.heading(level: 2), in: "h", removing: 0..<3))

    let caret = page.pick(.heading(level: 1), in: "h", removing: 0..<3)

    #expect(caret == Caret(block: "h", offset: 0))
    #expect(Lines.outline(page) == ["g bulletListItem 'Garden'", "  h heading ''"])
    #expect(Lines.find("h", in: page.blocks)?.props["level"]?.intValue == 1)
    #expect(page.document != document)
  }

  @Test func a_line_picked_after_a_nested_line_stays_nested() {
    var page = nestedWorld

    let caret = page.pick(.bullet, in: "s", removing: 6..<9)

    #expect(caret == Caret(block: "n1", offset: 0))
    #expect(
      Lines.outline(page).prefix(4) == [
        "g bulletListItem 'Garden'", "  d bulletListItem '/h1'", "  s bulletListItem 'Basil '",
        "  n1 bulletListItem ''",
      ])
  }

  @Test func the_range_must_start_at_a_slash() {
    var page = world(Self.b)
    let document = page.document

    #expect(!page.canPick(.quote, in: "b", removing: 4..<8))
    #expect(page.pick(.quote, in: "b", removing: 4..<8) == nil)
    #expect(page.pick(.quote, in: "b", removing: 5..<20) == nil)
    #expect(page.pick(.quote, in: "missing", removing: 0..<1) == nil)
    #expect(page.document == document)
  }

  @Test func a_to_do_takes_no_pick() {
    var page = world(Lines.line("t", "task", props: Self.todoProps, "/h2"))
    let document = page.document
    let kinds: [NewBlock.Kind] = [
      .paragraph, .heading(level: 2), .bullet, .numbered(start: nil), .quote, .divider, .todo,
    ]
    for target in kinds {
      #expect(!page.canPick(target, in: "t", removing: 0..<3), "\(target)")
      #expect(page.pick(target, in: "t", removing: 0..<3) == nil, "\(target)")
    }
    #expect(page.document == document)
  }

  @Test func a_chip_counts_as_words() {
    let chip = #"{"type":"dateMention","props":{"eventId":"e","date":"2026-10-22","time":""}}"#
    var page = world(Lines.block("c", words: [chip, Lines.run("/q")]))

    let caret = page.pick(.quote, in: "c", removing: 1..<3)

    #expect(caret == Caret(block: "n1", offset: 0))
    #expect(Lines.outline(page) == ["c paragraph '\u{FFFC}'", "n1 quote ''"])
  }

  @Test func a_numbered_line_starts_at_one() {
    var page = world(Self.b)

    _ = page.pick(.numbered(start: nil), in: "b", removing: 5..<8)

    #expect(Lines.find("n1", in: page.blocks)?.props["start"] == nil)
    #expect(Lines.find("n1", in: page.blocks)?.type == "numberedListItem")
  }

  @Test func a_pick_is_one_change_and_ends_a_shortcut_s_undo() {
    var page = world(Self.a, Self.b)
    #expect(page.pick(.bullet, in: "a", removing: 0..<3) != nil)
    // Backspace straight after is the ordinary rule: nothing of a shortcut to put back.
    #expect(page.press(.backspace, at: Caret(block: "a", offset: 0)) == Caret(block: "a", offset: 0))
    #expect(Lines.outline(page) == ["a paragraph ''", "b paragraph 'Call /h2'"])
  }
}
