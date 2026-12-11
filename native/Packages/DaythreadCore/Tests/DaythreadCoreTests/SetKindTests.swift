import Testing

@testable import DaythreadCore

/// A line's kind set in place (the shortcut, `/` and Aa, design §19.5), with the web's `canHoldHeading`.
@Suite struct SetKindTests {
  private static let red = #"{"backgroundColor":"default","textColor":"red","textAlignment":"left"}"#
  private static let todo = #"{"taskId":"editor-task:t","role":"plan","planDate":"2026-11-26"}"#
  private static let nested = Lines.line("c", "Child")

  private func dayPage(_ blocks: String..., date: String? = "2026-11-26") -> EditablePage {
    Lines.editable("[\(blocks.joined(separator: ","))]", pageDate: date.flatMap { LocalDate($0) })
  }

  private func plan() -> String {
    Lines.line("p", "paragraph", props: Self.red, "Plan", children: [Self.nested])
  }

  @Test func a_line_becomes_each_kind_keeping_its_words_colours_and_nested_lines() throws {
    let cases: [(NewBlock.Kind, String, String?)] = [
      (.bullet, "bulletListItem", nil),
      (.numbered(start: nil), "numberedListItem", nil),
      (.quote, "quote", nil),
    ]
    for (target, type, level) in cases {
      var page = dayPage(plan())

      let result = page.setKind(target, of: "p")
      let made = try #require(result, "\(type)")

      #expect(made.id == "p" && made.type == type, "\(type)")
      let stored = try #require(Lines.find("p", in: page.blocks), "\(type)")
      #expect(stored.type == type, "\(type)")
      #expect(InlineContent(stored.content).plain == "Plan", "\(type)")
      #expect(stored.props["textColor"]?.stringValue == "red", "\(type)")
      #expect(stored.props["level"].map { JSON.write($0) } == level, "\(type)")
      #expect(stored.children.map(\.id) == ["c"], "\(type)")
      #expect(page.document != Lines.document(plan()), "\(type)")
    }

    // A heading, on a line with none nested.
    var alone = dayPage(Lines.line("p", "Plan"))
    #expect(alone.setKind(.heading(level: 3), of: "p")?.type == "heading")
    #expect(Lines.find("p", in: alone.blocks)?.props["level"]?.intValue == 3)

    // Back to a paragraph from a bullet.
    var bullet = dayPage(Lines.line("p", "bulletListItem", props: Self.red, "Plan", children: [Self.nested]))
    let back = bullet.setKind(.paragraph, of: "p")
    #expect(back?.type == "paragraph")
    #expect(Lines.find("p", in: bullet.blocks)?.props["textColor"]?.stringValue == "red")
    #expect(InlineContent(Lines.find("p", in: bullet.blocks)?.content).plain == "Plan")
    #expect(Lines.find("p", in: bullet.blocks)?.children.map(\.id) == ["c"])
  }

  @Test func a_line_made_a_to_do_gets_the_editor_s_task_id() throws {
    var page = dayPage(plan())
    try #require(page.setKind(.todo, of: "p") != nil)
    let stored = try #require(Lines.find("p", in: page.blocks))
    #expect(stored.type == "task")
    #expect(stored.props["taskId"]?.stringValue == "editor-task:p")
    #expect(stored.props["role"]?.stringValue == "plan")
    #expect(stored.props["planDate"]?.stringValue == "2026-11-26")
    #expect(InlineContent(stored.content).plain == "Plan")
    #expect(stored.children.map(\.id) == ["c"])

    var undated = dayPage(plan(), date: nil)
    try #require(undated.setKind(.todo, of: "p") != nil)
    let reference = try #require(Lines.find("p", in: undated.blocks))
    #expect(reference.props["role"]?.stringValue == "reference")
    #expect(reference.props["planDate"]?.stringValue == "")
  }

  @Test func a_to_do_turns_into_nothing() {
    let targets: [NewBlock.Kind] = [
      .paragraph, .heading(level: 1), .bullet, .numbered(start: nil), .quote, .divider, .todo,
    ]
    for target in targets {
      let document = Lines.document(Lines.line("t", "task", props: Self.todo, "Call"))
      var page = Lines.editable(document, pageDate: LocalDate("2026-11-26"))

      #expect(page.setKind(target, of: "t") == nil, "\(target)")
      #expect(page.document == document, "\(target)")
    }
  }

  @Test func the_kind_a_line_has_is_refused() {
    let heading = #"{"backgroundColor":"default","textColor":"default","textAlignment":"left","level":2,"isToggleable":false}"#
    let numbered = #"{"backgroundColor":"default","textColor":"default","textAlignment":"left","start":3}"#
    let cases: [(String, String, NewBlock.Kind)] = [
      ("p", Lines.line("p", "Plan"), .paragraph),
      ("h", Lines.line("h", "heading", props: heading, "Title"), .heading(level: 2)),
      ("n", Lines.line("n", "numberedListItem", props: numbered, "Step"), .numbered(start: nil)),
      ("b", Lines.line("b", "bulletListItem", "Item"), .bullet),
      ("q", Lines.line("q", "quote", props: #"{"backgroundColor":"default","textColor":"default"}"#, "Said"), .quote),
    ]
    for (id, stored, target) in cases {
      let document = Lines.document(stored)
      var page = Lines.editable(document)

      #expect(page.setKind(target, of: id) == nil, "\(target)")
      #expect(page.document == document, "\(target)")
    }

    var other = Lines.editable(Lines.document(Lines.line("h", "heading", props: heading, "Title")))
    let changed = other.setKind(.heading(level: 1), of: "h")
    #expect(changed?.type == "heading")
    #expect(Lines.find("h", in: other.blocks)?.props["level"]?.intValue == 1)
  }

  @Test func a_heading_needs_the_top_level_and_no_nested_lines() throws {
    let nestedBullet = Lines.line("n", "bulletListItem", "Under")
    let parent = Lines.line("b", "bulletListItem", "Over", children: [nestedBullet])
    let document = Lines.document(parent, Lines.line("z", "bulletListItem", "Alone"))

    var inner = Lines.editable(document)
    #expect(inner.setKind(.heading(level: 2), of: "n") == nil)
    #expect(inner.document == document)

    var outer = Lines.editable(document)
    #expect(outer.setKind(.heading(level: 2), of: "b") == nil)
    #expect(outer.document == document)

    var alone = Lines.editable(document)
    let result = alone.setKind(.heading(level: 2), of: "z")
    let made = try #require(result)
    #expect(made.type == "heading")
  }

  @Test func a_divider_is_no_kind_to_set() {
    let document = Lines.document(Lines.line("p", "Plan"))
    var page = Lines.editable(document)

    #expect(page.setKind(.divider, of: "p") == nil)
    #expect(page.document == document)
  }

  @Test func the_typed_shortcut_still_makes_a_nested_heading() {
    let document = Lines.document(Lines.line("p", "bulletListItem", "Over", children: [Lines.line("l", "")]))
    var page = Lines.editable(document)
    var caret = EditablePage.Caret(block: "l", offset: 0)
    for character in "## " {
      caret = page.replaceText(in: "l", range: caret.offset..<caret.offset, with: String(character))
    }

    #expect(caret == EditablePage.Caret(block: "l", offset: 0))
    #expect(Lines.outline(page) == ["p bulletListItem 'Over'", "  l heading ''"])
    #expect(Lines.find("l", in: page.blocks)?.props["level"]?.intValue == 2)
  }

  @Test func an_unreadable_page_or_an_unknown_line_changes_nothing() {
    var broken = Lines.editable("not a document")
    #expect(broken.setKind(.bullet, of: "p") == nil)
    #expect(broken.document == "not a document")

    let document = Lines.document(Lines.line("p", "Plan"), Lines.block("d", "divider"))
    var page = Lines.editable(document)
    #expect(page.setKind(.bullet, of: "missing") == nil)
    // A block the app draws no words of is no line of the page to set.
    #expect(page.setKind(.bullet, of: "d") == nil)
    #expect(page.document == document)
  }
}
