import DaythreadCore
import DaythreadSync
import Foundation
import Testing

@testable import DaythreadUI

/// Thursday, the day these tests run on.
private let today = LocalDate("2026-11-26")!
private let friday = LocalDate("2026-11-27")!
/// Noon UTC on Thursday, Nov 26 2026.
private let thursdayNoon = Date(timeIntervalSince1970: 1_795_694_400)

/// A row action sent from a screen with no page of its own (the Tasks screen, `native-phase-1.md` §15.6): there is no
/// page for the server's answer not to overtake.
@MainActor
@Suite struct ActWithoutAPageTests {
  @Test func not_today_with_no_page_to_wait_for_is_sent_and_worded() async throws {
    let clock = Clock()
    clock.date = thursdayNoon
    let h = try await Harness(
      copy: try copy(
        pages: [page(today, [row("r1", "t1", "Water the plants")])],
        tasks: [task("t1", "Water the plants", due: friday)]),
      clock: clock, sleep: neverEnding)
    await h.server.add([
      applied(try changes(from: 1, to: 2), receipt: .object(["message": .string("Set aside")]))
    ])

    let acted = await h.model.act(
      .notToday, taskId: "t1", pageId: nil, pageDate: today, owner: "one", still: { true })

    guard case .done(let text, let operationId) = acted else {
      Issue.record("not done: \(acted)")
      return
    }
    #expect(text == "Not today — won’t carry over · due Fri still tracked")
    #expect(!operationId.isEmpty)
    let sent = try #require(await h.server.sent.last)
    #expect(JSON.write(sent) == #"{"type":"not-today","taskId":"t1","date":"2026-11-26","onlyThisDay":true}"#)
  }

  /// With a page named, the action waits for that page's words to be saved first, and is not sent when they cannot
  /// be; with none, there is nothing to wait for and it goes.
  @Test func a_page_with_unsaved_words_holds_an_action_that_names_it_and_not_one_that_does_not() async throws {
    let clock = Clock()
    clock.date = thursdayNoon
    let todayPage = page(today, [line("a", "Morning"), row("r1", "t1", "Water the plants")])
    let h = try await Harness(
      copy: try copy(pages: [todayPage], tasks: [task("t1", "Water the plants")]), clock: clock, sleep: neverEnding)
    let day = try RowScreen(h.model)
    defer { day.close() }
    try day.type(" now", atEndOf: "Morning")
    try await soon { !h.model.state.drafts.isEmpty }

    // Stuck: the server will not take the document, so the page's save cannot be made.
    await h.server.add([.saved(.refused(message: "The document is not acceptable"))])
    let named = await h.model.act(
      .notToday, taskId: "t1", pageId: "day:2026-11-26", pageDate: today, owner: "one", still: { true })
    #expect(named == .notDone)
    let sentAfterNamed = await h.server.sent.compactMap { $0.objectValue?["type"]?.stringValue }
    #expect(sentAfterNamed == ["save-editor"], "its save was tried and the command was not sent")

    await h.server.add([applied(try changes(from: 1, to: 2), receipt: .object(["message": .string("Set aside")]))])
    let unnamed = await h.model.act(
      .notToday, taskId: "t1", pageId: nil, pageDate: today, owner: "one", still: { true })
    guard case .done = unnamed else {
      Issue.record("not done: \(unnamed)")
      return
    }
    #expect(await h.server.sent.last?.objectValue?["type"]?.stringValue == "not-today")
  }
}
