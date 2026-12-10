import DaythreadCore
import Foundation
import Testing

@testable import DaythreadEditor

/// A `@date` chip as an inline item: the event `id` on `date`, at `time` (`HH:mm`, or empty for all day).
private func dateChip(_ date: String, _ time: String = "", id: String = "e") -> JSONValue {
  .object([
    "type": .string("dateMention"),
    "props": .object(["eventId": .string(id), "date": .string(date), "time": .string(time)]),
  ])
}

/// What one token run of the words holds, as a client reads it.
private struct TokenRun: Equatable {
  var text: String
  var token: Int
  var face: ChipFace?
}

private func tokenRuns(_ drawn: AttributedString) -> [TokenRun] {
  drawn.runs.compactMap { run in
    run.attributes[InlineToken.self].map { number in
      TokenRun(
        text: String(drawn[run.range].characters), token: number, face: run.attributes[InlineDateChip.self])
    }
  }
}

/// Each chip's face (its day, its label read against today, the name of its VoiceOver action) on its token's run;
/// the characters stay the chip's stored words.
@Suite struct ChipFaceTests {
  private let pageDay = LocalDate("2026-11-26")
  private let today = LocalDate("2026-11-26")
  private let tomorrow = ChipFace(
    date: LocalDate("2026-11-27")!, label: "Tomorrow · 3 PM", dayName: "Fri, Nov 27")

  private func edited(
    _ items: [JSONValue], pageDate: LocalDate?, today: LocalDate?, workspace: Workspace? = nil
  ) throws -> AttributedString {
    InlineAttributedText.make(
      InlineContent(.array(items)), pageDate: pageDate, today: today, in: try workspace ?? makeWorkspace())
  }

  private func shown(_ items: [JSONValue], pageDate: LocalDate?, today: LocalDate?) throws -> AttributedString {
    InlineAttributedText.make(.array(items), pageDate: pageDate, today: today, in: try makeWorkspace())
  }

  @Test func a_chip_carries_its_face_when_made_with_a_today() throws {
    let drawn = try edited([run("Call "), dateChip("2026-11-27", "15:00")], pageDate: pageDay, today: today)
    #expect(tokenRuns(drawn) == [TokenRun(text: "@Nov 27 3pm", token: 0, face: tomorrow)])
    #expect(String(drawn.characters) == "Call @Nov 27 3pm")
  }

  @Test func without_a_today_a_chip_has_no_face() throws {
    let drawn = try edited([run("Call "), dateChip("2026-11-27", "15:00")], pageDate: pageDay, today: nil)
    #expect(tokenRuns(drawn) == [TokenRun(text: "@Nov 27 3pm", token: 0, face: nil)])
    let shownWords = try shown([run("Call "), dateChip("2026-11-27", "15:00")], pageDate: pageDay, today: nil)
    #expect(tokenRuns(shownWords) == [TokenRun(text: "@Nov 27 3pm", token: 0, face: nil)])
  }

  @Test func a_page_reference_has_no_face() throws {
    let target = try #require(
      Page(.object([
        "id": .string("doc-a"), "type": .string("document"), "date": .null, "title": .string("Reading list"),
        "document": .string("[]"),
      ])))
    let reference: JSONValue = .object([
      "type": .string("pageRef"), "props": .object(["pageId": .string("doc-a"), "refId": .string("r")]),
    ])
    let drawn = try edited(
      [run("See "), reference], pageDate: pageDay, today: today, workspace: try makeWorkspace(pages: [target]))
    #expect(tokenRuns(drawn) == [TokenRun(text: "Reading list", token: 0, face: nil)])
  }

  @Test func a_malformed_chip_has_no_face() throws {
    let drawn = try edited([run("Call "), dateChip("2026-11-27", "15:00", id: "")], pageDate: pageDay, today: today)
    #expect(drawn.runs.allSatisfy { $0.attributes[InlineDateChip.self] == nil })
    // On the shown path it is drawn as before: not a token.
    let shownWords = try shown([run("Call "), dateChip("2026-11-27", "15:00", id: "")], pageDate: pageDay, today: today)
    #expect(tokenRuns(shownWords).isEmpty)
    #expect(shownWords.runs.allSatisfy { $0.attributes[InlineDateChip.self] == nil })
  }

  @Test func the_shown_path_marks_a_chip_as_one_token() throws {
    let items = [run("Call "), dateChip("2026-11-27", "15:00"), run(" or "), dateChip("2026-12-01", id: "f")]
    let drawn = try shown(items, pageDate: pageDay, today: today)
    let later = ChipFace(date: LocalDate("2026-12-01")!, label: "Tue, Dec 1", dayName: "Tue, Dec 1")
    #expect(tokenRuns(drawn) == [
      TokenRun(text: "@Nov 27 3pm", token: 0, face: tomorrow), TokenRun(text: "@Dec 1", token: 1, face: later),
    ])
    #expect(String(drawn.characters) == InlineText.plain(.array(items), pageDate: pageDay))
  }

  @Test func a_chip_inside_a_link_is_marked_as_one_outside_it_is() throws {
    let linked: JSONValue = .object([
      "type": .string("link"), "href": .string("https://example.com"),
      "content": .array([run("at "), dateChip("2026-11-27", "15:00")]),
    ])
    let onShown = try shown([linked], pageDate: pageDay, today: today)
    #expect(tokenRuns(onShown) == [TokenRun(text: "@Nov 27 3pm", token: 0, face: tomorrow)])
    let onEdited = try edited([linked], pageDate: pageDay, today: today)
    #expect(tokenRuns(onEdited) == [TokenRun(text: "@Nov 27 3pm", token: 0, face: tomorrow)])
  }

  @Test func on_a_page_with_no_date_the_year_is_today_s() throws {
    let drawn = try edited([dateChip("2027-01-05")], pageDate: nil, today: today)
    let expected = ChipFace(
      date: LocalDate("2027-01-05")!, label: "Tue, Jan 5, 2027", dayName: "Tue, Jan 5, 2027")
    #expect(tokenRuns(drawn).map(\.face) == [expected])
  }

  @Test func spoken_words_read_each_chip_as_its_label() throws {
    let items = [run("Call "), dateChip("2026-11-27", "15:00")]
    #expect(InlineAttributedText.spoken(try edited(items, pageDate: pageDay, today: today)) == "Call Tomorrow · 3 PM")
    #expect(InlineAttributedText.spoken(try shown(items, pageDate: pageDay, today: today)) == "Call Tomorrow · 3 PM")
    #expect(InlineAttributedText.spoken(try edited(items, pageDate: pageDay, today: nil)) == "Call @Nov 27 3pm")
    let plain = try edited([run("Call "), run("Sam", ["bold": .bool(true)])], pageDate: pageDay, today: today)
    #expect(InlineAttributedText.spoken(plain) == "Call Sam")
  }
}
