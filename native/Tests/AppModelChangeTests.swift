import DaythreadCore
import DaythreadSync
import Foundation
import Testing

@testable import DaythreadUI

private let today = LocalDate("2026-11-26")!
private let todayPageId = "day:2026-11-26"

private func type(of action: JSONValue) -> String? { action.objectValue?["type"]?.stringValue }

/// `AppModel.change` (`native-phase-1.md` §17.9): the generic step of a row's action, answering what it came to and the
/// published number of the state holding the answer.
@MainActor
@Suite struct AppModelChangeTests {
  private var planRead: JSONValue { Command.planTask(taskId: "read", date: today, from: nil, today: today) }

  private func sentTypes(_ h: Harness) async -> [String?] { await h.server.sent.map { type(of: $0) } }

  @Test func change_answers_the_published_number_of_the_state_holding_the_answer() async throws {
    let h = try await TasksScreen.harness()
    await h.server.add([applied(try changes(from: 1, to: 2), receipt: .object(["message": .string("Planned")]))])
    let before = h.model.state.published

    let changed = await h.model.change(
      planRead, taskId: "read", notOvertaking: nil, owner: "one", notice: { _ in "notice" }, still: { true })

    let operationId = try #require(await h.server.operationIds.last)
    let number = try #require(changed.published)
    #expect(number > before, "not the number of a state that came before the answer")
    #expect(number == h.model.state.published, "the answer's own state, and no later one has arrived")
    #expect(h.model.workspace?.revision == 2, "the state numbered so draws the answer")
    #expect(changed.acted == .done(text: "notice", operationId: operationId))
  }

  @Test func the_notice_is_handed_the_receipt() async throws {
    let h = try await TasksScreen.harness()
    let receipt: JSONValue = .object(["message": .string("Planned")])
    await h.server.add([applied(try changes(from: 1, to: 2), receipt: receipt)])
    var handed: [JSONValue?] = []

    _ = await h.model.change(
      planRead, taskId: "read", notOvertaking: nil, owner: "one",
      notice: {
        handed.append($0)
        return "notice"
      }, still: { true })

    #expect(handed == [receipt])
  }

  @Test func an_already_applied_answer_hands_the_notice_no_receipt() async throws {
    let h = try await TasksScreen.harness()
    var full = try #require(try TasksFixtures.workspace().json().objectValue)
    full["revision"] = .number("2")
    // The engine loads the whole copy to be sure of what the server already did.
    await h.server.add([
      .outcome(.alreadyApplied(owner: "one")),
      .workspace(.full(try #require(Workspace(.object(full))), owner: "one")),
    ])
    let before = h.model.state.published
    var calls = 0
    var handed: JSONValue?

    let changed = await h.model.change(
      planRead, taskId: "read", notOvertaking: nil, owner: "one",
      notice: {
        calls += 1
        handed = $0
        return "notice"
      }, still: { true })

    #expect(calls == 1)
    #expect(handed == nil)
    guard case .done(let text, _) = changed.acted else {
      Issue.record("not done: \(changed.acted)")
      return
    }
    #expect(text == "notice")
    // The number is the state the whole load publishes, which is what the answer then names.
    let number = try #require(changed.published)
    #expect(number > before)
    #expect(number == h.model.state.published)
  }

  @Test func still_false_sends_nothing() async throws {
    let h = try await TasksScreen.harness()

    let changed = await h.model.change(
      planRead, taskId: "read", notOvertaking: nil, owner: "one", notice: { _ in "notice" }, still: { false })
    try await turns()

    #expect(changed == Changed(acted: .notDone, published: nil))
    #expect(await h.server.sent.filter { type(of: $0) == "plan-task" }.isEmpty)
  }

  @Test func a_to_do_not_drawn_sends_nothing() async throws {
    let h = try await TasksScreen.harness()

    let changed = await h.model.change(
      planRead, taskId: "nope", notOvertaking: nil, owner: "one", notice: { _ in "notice" }, still: { true })
    try await turns()

    #expect(changed == Changed(acted: .notDone, published: nil))
    #expect(await h.server.sent.filter { type(of: $0) == "plan-task" }.isEmpty)
  }

  @Test func a_refusal_is_not_done_with_no_number() async throws {
    let h = try await TasksScreen.harness()
    // A refusal makes the engine load the copy once more before it answers.
    await h.server.add([
      .outcome(.refused(message: "Not allowed", owner: "one")), .workspace(.unchanged(revision: 1, owner: "one")),
    ])

    let changed = await h.model.change(
      planRead, taskId: "read", notOvertaking: nil, owner: "one", notice: { _ in "notice" }, still: { true })

    #expect(changed == Changed(acted: .notDone, published: nil))
    #expect(await sentTypes(h) == ["plan-task"])
  }

  @Test func his_words_go_before_the_command() async throws {
    let h = try await TasksScreen.harness()
    // The Tasks screen is up, as in `TasksActionTests`.
    let tasks = try TasksScreen(h)
    defer { tasks.close() }
    try await soon { tasks.items(.today).contains { $0.taskId == "pack" } }
    let base = try #require(h.model.workspace?.page(todayPageId)?.document)
    let line = Block(
      id: "typed-line", type: "paragraph", props: [:],
      content: .array([.object(["type": .string("text"), "text": .string("Walk"), "styles": .object([:])])]),
      children: [])
    let document = Document.write(Document.blocks(base) + [line])
    h.model.wrote(pageId: todayPageId, document: document, singleDeleteIds: [], startedFrom: base, owner: "one")
    try await soon { !h.model.state.drafts.isEmpty }
    var savedPage = try #require(try TasksFixtures.workspace().page(todayPageId)?.raw)
    savedPage["document"] = .string(document)
    await h.server.add([
      savedAs(try changes(from: 1, to: 2, pages: [.object(savedPage)])), applied(try changes(from: 2, to: 3)),
    ])

    let changed = await h.model.change(
      planRead, taskId: "read", notOvertaking: todayPageId, owner: "one", notice: { _ in "notice" }, still: { true })

    let operationId = try #require(await h.server.operationIds.last)
    #expect(await sentTypes(h) == ["save-editor", "plan-task"])
    #expect(changed.acted == .done(text: "notice", operationId: operationId))
    #expect(changed.published != nil)
  }

  /// His words are handed over before `still()` is asked: when it is, nothing of his waits to reach the engine.
  @Test func still_is_asked_once_his_words_are_handed_over() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    defer { tasks.close() }
    try await soon { tasks.items(.today).contains { $0.taskId == "pack" } }
    let base = try #require(h.model.workspace?.page(todayPageId)?.document)
    let line = Block(
      id: "typed-line", type: "paragraph", props: [:],
      content: .array([.object(["type": .string("text"), "text": .string("Walk"), "styles": .object([:])])]),
      children: [])
    let document = Document.write(Document.blocks(base) + [line])
    h.model.wrote(pageId: todayPageId, document: document, singleDeleteIds: [], startedFrom: base, owner: "one")
    #expect(h.model.wordsOnTheirWay, "typed and not yet handed over")
    var waitedWhenAsked: Bool?

    let changed = await h.model.change(
      planRead, taskId: "read", notOvertaking: todayPageId, owner: "one", notice: { _ in "notice" },
      still: {
        waitedWhenAsked = h.model.wordsOnTheirWay
        return false
      })
    try await turns()

    #expect(waitedWhenAsked == false)
    #expect(changed == Changed(acted: .notDone, published: nil))
    #expect(await h.server.sent.filter { type(of: $0) == "plan-task" }.isEmpty)
  }
}
