import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadUI

/// Thursday, the day these tests run on.
private let today = LocalDate("2026-11-26")!
private let tomorrow = LocalDate("2026-11-27")!
/// Noon UTC on Thursday, Nov 26 2026.
private let thursdayNoon = Date(timeIntervalSince1970: 1_795_694_400)

private func type(of action: JSONValue) -> String? { action.objectValue?["type"]?.stringValue }

/// One action at a time, for the whole app (`native-phase-1.md` §15.6, D8): the model holds the action out, whichever
/// screen began it, and a screen starts nothing while another holds one.
@MainActor
@Suite struct ActionGateTests {
  private final class Holder {}

  private var thursday: Clock {
    let clock = Clock()
    clock.date = thursdayNoon
    return clock
  }

  /// Today's page, holding a plan row of `t1`.
  private func harness() async throws -> Harness {
    try await Harness(
      copy: try copy(
        pages: [page(today, [line("a", "Morning"), row("r1", "t1", "Water the plants")])],
        tasks: [task("t1", "Water the plants")]),
      clock: thursday, sleep: neverEnding)
  }

  /// The server's answer to `t1` moved to tomorrow; the slot is `operationId`'s when it names one.
  private func movedToTomorrow(undo operationId: String? = nil) throws -> TestServer.Reply {
    applied(
      try changes(
        from: 1, to: 2,
        pages: [
          page(today, [line("a", "Morning")]),
          page(tomorrow, [row("r1", "t1", "Water the plants", on: tomorrow)]),
        ], undo: operationId))
  }

  @Test func one_begun_on_one_holder_refuses_another() async throws {
    let h = try await harness()
    let a = Holder()
    let b = Holder()
    #expect(!h.model.actionIsOut)

    #expect(h.model.beginAction(for: a))
    #expect(h.model.actionIsOut)
    #expect(!h.model.beginAction(for: b), "another holder is refused")
    #expect(!h.model.beginAction(for: a), "and so is the same one")

    h.model.endAction(for: b)
    #expect(h.model.actionIsOut, "only its holder ends it")
    h.model.endAction(for: a)
    #expect(!h.model.actionIsOut)
    #expect(h.model.beginAction(for: b))
    h.model.endAction(for: b)
  }

  @Test func the_day_screen_starts_nothing_while_another_holder_has_one_out() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    let other = Holder()
    #expect(h.model.beginAction(for: other))

    // The refusal is made in the swipe's own call (the editor hands the request on, and the screen's guard returns),
    // and leaves nothing to wait for; an action begun would have dimmed the row and held the rows' actions in it.
    try day.swipe("Water the plants", "Tomorrow")
    #expect(!day.editor.pausesRowActions, "no action of the screen's began")
    #expect(try !day.dimmed("Water the plants"))
    #expect(day.notice == nil)
    #expect(await h.server.sent.isEmpty, "nothing is sent")

    h.model.endAction(for: other)
    await h.server.add([try movedToTomorrow()])
    try day.swipe("Water the plants", "Tomorrow")
    try await soon { day.notice != nil }
    #expect(await h.server.sent.map { type(of: $0) } == ["plan-task"])
    #expect(day.notice?.text == "Moved to Fri, Nov 27")
    day.close()
  }

  @Test func the_day_screens_action_is_the_models() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    await h.server.holdCommands()
    try day.swipe("Water the plants", "Tomorrow")
    #expect(h.model.actionIsOut, "held from the tap")
    let other = Holder()
    #expect(!h.model.beginAction(for: other), "another screen is refused while it is out")

    await h.server.callHeld()
    await h.server.add([try movedToTomorrow()])
    await h.server.release()
    try await soon { !h.model.actionIsOut }
    try await soon { day.notice != nil }
    #expect(day.notice?.text == "Moved to Fri, Nov 27")
    day.close()
  }

  @Test func the_day_screen_gone_lets_go_of_its_action() async throws {
    let h = try await harness()
    var day: RowScreen? = try RowScreen(h.model)
    await h.server.holdCommands()
    try day?.swipe("Water the plants", "Tomorrow")
    await h.server.callHeld()
    #expect(h.model.actionIsOut)

    day?.close()
    day?.window.rootViewController = nil
    day = nil
    try await soon { !h.model.actionIsOut }
    #expect(await h.server.waitingCalls == 1, "let go while its command is still out")
    await h.server.release()
  }

  @Test func the_day_screen_gone_lets_go_of_the_undo_slot() async throws {
    let h = try await harness()
    var day: RowScreen? = try RowScreen(h.model)
    await h.server.holdCommands()
    try day?.swipe("Water the plants", "Tomorrow")
    await h.server.callHeld()
    let operationId = try #require(await h.server.operationIds.last)
    await h.server.add([try movedToTomorrow(undo: operationId)])
    await h.server.release()
    try await soon { day?.notice?.undoing == operationId }
    #expect(h.model.holdsUndoSlot, "the notice offers the Undo the slot holds")

    day?.close()
    day?.window.rootViewController = nil
    day = nil
    try await soon { !h.model.holdsUndoSlot }
  }
}
