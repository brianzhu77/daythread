import Testing

@testable import DaythreadCore

/// A `/` item picked from the list the bar's `+` opened (Ruling 1): no `/` was typed, so the range removed is the
/// query alone, empty at first.
@Suite struct ButtonPickTests {
  private typealias Caret = EditablePage.Caret

  private static let todoProps = #"{"taskId":"editor-task:t","role":"plan","planDate":"2026-11-26"}"#

  private func world(_ blocks: String...) -> EditablePage {
    Lines.editable("[\(blocks.joined(separator: ","))]", pageDate: LocalDate("2026-11-26"))
  }

  @Test func a_button_pick_needs_no_slash() {
    var page = world(Lines.line("p", "Long walk"), Lines.line("e", ""))

    #expect(page.canPick(.heading(level: 2), in: "p", removing: 4..<4, opener: .button))
    let caret = page.pick(.heading(level: 2), in: "p", removing: 4..<4, opener: .button)

    #expect(caret == Caret(block: "n1", offset: 0))
    #expect(Lines.outline(page) == ["p paragraph 'Long walk'", "n1 heading ''", "e paragraph ''"])
    #expect(Lines.written("p", in: page) == Lines.line("p", "Long walk"))
  }

  @Test func a_button_pick_on_an_empty_line_changes_the_line() {
    var page = world(Lines.line("e", ""))

    let caret = page.pick(.bullet, in: "e", removing: 0..<0, opener: .button)

    #expect(caret == Caret(block: "e", offset: 0))
    #expect(Lines.outline(page) == ["e bulletListItem ''"])
  }

  @Test func a_button_pick_takes_its_query() {
    var page = world(Lines.line("p", "Longhea walk"))

    let caret = page.pick(.heading(level: 2), in: "p", removing: 4..<7, opener: .button)

    #expect(caret == Caret(block: "n1", offset: 0))
    #expect(Lines.outline(page) == ["p paragraph 'Long walk'", "n1 heading ''"])
  }

  @Test func a_button_pick_is_refused_in_a_to_do() {
    let document = Lines.document(Lines.line("t", "task", props: Self.todoProps, "Call"))
    var page = Lines.editable(document, pageDate: LocalDate("2026-11-26"))

    #expect(!page.canPick(.bullet, in: "t", removing: 4..<4, opener: .button))
    #expect(page.pick(.bullet, in: "t", removing: 4..<4, opener: .button) == nil)
    #expect(page.document == document)
  }

  @Test func a_button_pick_s_range_stays_inside_the_words() {
    let page = world(Lines.line("p", "Long walk"))

    #expect(!page.canPick(.bullet, in: "p", removing: 8..<12, opener: .button))
    #expect(!page.canPick(.bullet, in: "p", removing: -1..<0, opener: .button))
    #expect(page.canPick(.bullet, in: "p", removing: 9..<9, opener: .button))
  }

  @Test func a_typed_pick_still_needs_its_slash() {
    let document = Lines.document(Lines.line("p", "Long walk"))
    var page = Lines.editable(document, pageDate: LocalDate("2026-11-26"))

    #expect(!page.canPick(.heading(level: 2), in: "p", removing: 4..<4, opener: .typed))
    #expect(!page.canPick(.heading(level: 2), in: "p", removing: 4..<4))
    #expect(!page.canPick(.heading(level: 2), in: "p", removing: 0..<4))
    #expect(page.pick(.heading(level: 2), in: "p", removing: 4..<4) == nil)
    #expect(page.document == document)
  }
}
