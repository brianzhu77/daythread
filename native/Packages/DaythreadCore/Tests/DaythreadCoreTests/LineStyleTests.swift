import Testing

@testable import DaythreadCore

/// The line's style as the web's Aa names it (`lineStyles` and `styleOf`, `page-editor.tsx:196-205`), and the page's
/// answer to whether a kind may be set (design §19.7).
@Suite struct LineStyleTests {
  private static let todoProps = #"{"taskId":"editor-task:t","role":"plan","planDate":"2026-11-26"}"#

  private static func headingProps(_ level: Int) -> String {
    #"{"backgroundColor":"default","textColor":"default","textAlignment":"left","level":\#(level),"isToggleable":false}"#
  }

  @Test func the_eight_styles_in_the_web_s_order() {
    #expect(
      LineStyle.allCases.map(\.title) == [
        "Body", "Heading 1", "Heading 2", "Heading 3", "Bullet", "Numbered", "To-do", "Quote",
      ])
    #expect(
      LineStyle.allCases.map(\.kind) == [
        .paragraph, .heading(level: 1), .heading(level: 2), .heading(level: 3), .bullet, .numbered(start: nil), .todo,
        .quote,
      ])
  }

  @Test func a_line_reads_as_the_web_reads_it() {
    let numberedProps = #"{"backgroundColor":"default","textColor":"default","textAlignment":"left","start":4}"#
    let page = Lines.editable(
      Lines.document(
        Lines.line("p", "Plan"),
        Lines.line("h2", "heading", props: Self.headingProps(2), "Two"),
        Lines.line("h5", "heading", props: Self.headingProps(5), "Five"),
        Lines.line("t", "task", props: Self.todoProps, "Call"),
        Lines.line("n", "numberedListItem", props: numberedProps, "Fourth"),
        Lines.line("b", "bulletListItem", "Point"),
        Lines.line("q", "quote", "Said"),
        Lines.block("d", "divider", props: "{}")),
      pageDate: LocalDate("2026-11-26"))

    #expect(page.lineStyle(of: "p") == .body)
    #expect(page.lineStyle(of: "h2") == .heading2)
    #expect(page.lineStyle(of: "h5") == .heading3)
    #expect(page.lineStyle(of: "t") == .todo)
    #expect(page.lineStyle(of: "n") == .numbered)
    #expect(page.lineStyle(of: "b") == .bullet)
    #expect(page.lineStyle(of: "q") == .quote)
    #expect(page.lineStyle(of: "d") == nil)
    #expect(page.lineStyle(of: "nowhere") == nil)
  }

  @Test func can_set_kind_answers_as_set_kind_does() {
    let document = Lines.document(
      Lines.line("p", "Plan", children: [Lines.line("nb", "bulletListItem", "Nested")]),
      Lines.line("h", "heading", props: Self.headingProps(2), "Title", children: [Lines.line("hc", "Under")]),
      Lines.line("t", "task", props: Self.todoProps, "Call"),
      Lines.line("solo", "Alone"))
    let targets = LineStyle.allCases.map(\.kind) + [.divider, .heading(level: 4)]
    for block in ["p", "nb", "h", "t", "solo", "nowhere"] {
      for target in targets {
        let page = Lines.editable(document, pageDate: LocalDate("2026-11-26"))
        var copy = page

        let answer = page.canSetKind(target, of: block)

        #expect(answer == (copy.setKind(target, of: block) != nil), "\(block) \(target)")
        #expect(page.document == document, "\(block) \(target)")
      }
    }
  }
}
