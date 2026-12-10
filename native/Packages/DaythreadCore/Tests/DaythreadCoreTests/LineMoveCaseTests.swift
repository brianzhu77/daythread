import Testing

@testable import DaythreadCore

/// The shared cases of moving a line, of what a press holds and of the words of a hold (`fixtures/core/lines/`): the
/// Core answers as the web does, except where a case records `app` (a repeated id refuses the move).
@Suite struct LineMoveCaseTests {
  @Test(arguments: try Fixtures.moveCases())
  func every_move_case_answers_as_the_web(entry: JSONObject) throws {
    let name = try #require(entry["name"]?.stringValue)
    let document = try #require(entry["document"]?.stringValue, "document: \(name)")
    let moving = try #require(entry["moving"]?.arrayValue, "moving: \(name)").compactMap(\.stringValue)
    let target = try #require(entry["target"]?.objectValue, "target: \(name)")
    let place = try #require(target["place"]?.stringValue.flatMap(MovePlace.init), "place: \(name)")
    let to = MoveTarget(id: try #require(target["id"]?.stringValue, "target id: \(name)"), place: place)
    // `app` is the answer where the app refuses what the web does.
    let expected = try #require(entry["app"] ?? entry["after"], "after: \(name)")

    let moved = EditablePage(document: document, pageDate: nil).move(moving, to: to)

    if let after = expected.stringValue {
      let page = try #require(moved, "moved: \(name)")
      #expect(try JSON.parse(page.document) == JSON.parse(after), "\(name)")
    } else {
      #expect(moved == nil, "\(name)")
    }
  }

  @Test(arguments: try Fixtures.sectionCases())
  func every_section_case_holds_what_the_web_holds(entry: JSONObject) throws {
    let name = try #require(entry["name"]?.stringValue)
    let document = try #require(entry["document"]?.stringValue, "document: \(name)")
    let id = try #require(entry["id"]?.stringValue, "id: \(name)")
    let held = try #require(entry["held"]?.arrayValue, "held: \(name)").compactMap(\.stringValue)

    let answer = EditablePage(document: document, pageDate: nil).held(by: id)

    #expect(answer == (held.isEmpty ? nil : held), "\(name)")
  }

  @Test(arguments: try Fixtures.lineWordsCases())
  func every_words_case_reads_as_the_web(entry: JSONObject) throws {
    let name = try #require(entry["name"]?.stringValue)
    let document = try #require(entry["document"]?.stringValue, "document: \(name)")
    let id = try #require(entry["id"]?.stringValue, "id: \(name)")
    let page = EditablePage(document: document, pageDate: nil)
    let holds = try #require(page.held(by: id), "held: \(name)")

    #expect(page.heldLabel(holds) == entry["label"]?.stringValue, "label: \(name)")
    #expect(page.movedNotice(holds) == entry["notice"]?.stringValue, "notice: \(name)")
  }
}
