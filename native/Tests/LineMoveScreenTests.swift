import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadEditor
@testable import DaythreadUI

/// Thursday, the day these tests run on.
private let today = LocalDate("2026-11-26")!
private let tomorrow = LocalDate("2026-11-27")!
/// Noon UTC on Thursday, Nov 26 2026.
private let thursdayNoon = Date(timeIntervalSince1970: 1_795_694_400)

private func type(of action: JSONValue) -> String? { action.objectValue?["type"]?.stringValue }

/// Today's page holding `document` exactly as given: what the server answers a save of it with.
private func todayPage(document: String) -> JSONValue {
  .object([
    "id": .string("day:\(today.value)"), "type": .string("daily"), "date": .string(today.value),
    "title": .string(""), "document": .string(document),
  ])
}

/// The day screen's `Moved '…'` notice and its `Undo` (`native-phase-1.md` §19, D73): a drop says what it moved, with
/// an `Undo` that is the screen's own (`move-<uuid>`, not the server's slot) and puts the page back only while the
/// page is, byte for byte, the one the move made; any later change of his withdraws it.
@MainActor
@Suite(.serialized) struct LineMoveScreenTests {
  private let walkSwimRead = [line("w", "Walk"), line("s", "Swim"), line("r", "Read")]
  private let beforeWalk = MoveTarget(id: "w", place: .before)

  private var thursday: Clock {
    let clock = Clock()
    clock.date = thursdayNoon
    return clock
  }

  private func harness(lines: [String]? = nil) async throws -> Harness {
    try await Harness(
      copy: try copy(
        pages: [page(today, lines ?? walkSwimRead), page(tomorrow, [line("t", "Later")])],
        tasks: [task("t1", "Water the plants")]),
      clock: thursday, sleep: neverEnding)
  }

  /// Lets the run loop turn, so the strip's height reaches the list, then lays the screen out.
  private func settled(_ day: RowScreen) async throws {
    day.drawn()
    try await turns()
    day.drawn()
  }

  /// Moves `held` before `Walk` as a drop does, and returns the operation its notice's `Undo` names.
  private func move(_ held: String, in day: RowScreen, to target: MoveTarget? = nil) throws -> String {
    #expect(day.editor.moveHeld([held], to: target ?? beforeWalk) != nil, "the drop was taken")
    day.drawn()
    return try #require(day.notice?.undoing, "the notice offers Undo")
  }

  /// The documents of the page saves the server was sent, in order.
  private func saves(_ h: Harness) async -> [String] {
    await h.server.sent.compactMap { action in
      guard type(of: action) == "save-editor" else { return nil }
      return action.objectValue?["document"]?.stringValue
    }
  }

  /// Sends what the screen wrote, the server answering with today's page as `document` at `revision`, and waits until
  /// the state holding that answer is drawn.
  private func saveAnswered(_ h: Harness, _ day: RowScreen, echoing document: String, at revision: Int)
    async throws
  {
    await h.server.add([
      savedAs(try changes(from: revision - 1, to: revision, pages: [todayPage(document: document)]))
    ])
    await h.model.saveNow().value
    try await soon { h.model.state.workspace?.revision == revision && h.model.state.drafts.isEmpty }
    try await settled(day)
  }

  /// The notice's `Undo`, tapped as a finger does: down, then up inside.
  private func tapUndo(_ day: RowScreen) throws {
    let button = try #require(Self.button(in: day.screen.notice) { $0.configuration?.title == "Undo" }, "no Undo")
    button.sendActions(for: .touchDown)
    button.sendActions(for: .touchUpInside)
  }

  private static func button(in view: UIView, where matches: (UIButton) -> Bool) -> UIButton? {
    if let button = view as? UIButton, matches(button) { return button }
    for subview in view.subviews {
      if let found = button(in: subview, where: matches) { return found }
    }
    return nil
  }

  // MARK: Said, with Undo

  @Test func a_move_says_moved_with_undo() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(day.notice == nil, "nothing said before the drop")

    let operationId = try move("r", in: day)

    #expect(day.notice == Notice(text: "Moved 'Read'", kind: .done, undoing: operationId))
    #expect(operationId.hasPrefix("move-"))
    #expect(day.screen.screenNotice.offer == ScreenNotice.Offer(operationId: operationId, usesSlot: false))
    #expect(!day.screen.screenNotice.holdsSlot, "a move takes no Undo slot")
    #expect(day.words == ["Read", "Walk", "Swim"])
    let after = try #require(day.editor.document)
    try await saveAnswered(h, day, echoing: after, at: 2)
    let sent = await saves(h)
    #expect(sent.count == 1)
    #expect(sent.last?.hasSameCodeUnits(as: after) == true, "the moved page is saved")
    #expect(words(of: sent.last) == ["Read", "Walk", "Swim"])
    day.close()
  }

  @Test func undo_puts_the_page_back_and_closes_the_notice() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let before = try #require(day.editor.document)
    _ = try move("r", in: day)
    try await saveAnswered(h, day, echoing: try #require(day.editor.document), at: 2)

    try tapUndo(day)

    try await soon { day.notice == nil }
    #expect(day.words == ["Walk", "Swim", "Read"])
    try await saveAnswered(h, day, echoing: before, at: 3)
    let sent = await saves(h)
    #expect(sent.count == 2)
    #expect(sent.last?.hasSameCodeUnits(as: before) == true, "the page as it was before the move is saved")
    day.close()
  }

  /// The ordinary round trip: the move's save is answered with the page the screen sent, and that page drawn again
  /// from outside (`replace`) is the move's page still, byte for byte, so `Undo` is not refused.
  @Test func undo_after_the_save_s_echo_is_drawn_still_puts_the_page_back() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let before = try #require(day.editor.document)
    let operationId = try move("r", in: day)
    let after = try #require(day.editor.document)
    try await saveAnswered(h, day, echoing: after, at: 2)
    let echo = try #require(h.model.state.workspace?.page("day:\(today.value)")?.document)
    #expect(echo.hasSameCodeUnits(as: after), "the server's answer is the page sent")
    let workspace = try #require(h.model.workspace)
    day.editor.replace(document: echo, in: workspace)
    day.drawn()
    #expect(day.notice?.undoing == operationId, "a change from outside reports nothing: the Undo stands")

    try tapUndo(day)

    try await soon { day.notice == nil }
    #expect(day.words == ["Walk", "Swim", "Read"])
    try await saveAnswered(h, day, echoing: before, at: 3)
    #expect(await saves(h).last?.hasSameCodeUnits(as: before) == true)
    day.close()
  }

  // MARK: Withdrawn, or refused

  @Test func typing_after_a_move_withdraws_its_undo() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    _ = try move("r", in: day)

    try day.type("x", atEndOf: "Walk")

    #expect(day.notice?.undoing == nil, "his words are newer than the move")
    #expect(day.notice?.text == "Moved 'Read'", "the words stay")
    #expect(day.screen.screenNotice.offer == nil)
    #expect(day.words == ["Read", "Walkx", "Swim"])
    day.close()
  }

  @Test func an_undo_after_a_sync_changed_the_page_says_cant_undo() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let operationId = try move("r", in: day)
    try await saveAnswered(h, day, echoing: try #require(day.editor.document), at: 2)
    // Another device added a line to the moved page.
    await h.server.add([
      .workspace(
        .full(
          try copy(
            revision: 3,
            pages: [
              page(today, [line("r", "Read"), line("w", "Walk"), line("s", "Swim"), line("n", "Nap")]),
              page(tomorrow, [line("t", "Later")]),
            ],
            tasks: [task("t1", "Water the plants")]), owner: "one"))
    ])
    await h.model.refresh()
    try await soon { h.model.state.workspace?.revision == 3 }
    try await settled(day)
    #expect(day.words == ["Read", "Walk", "Swim", "Nap"])
    #expect(day.notice?.undoing == operationId, "a change from outside withdraws nothing by itself")

    try tapUndo(day)

    #expect(day.notice == Notice(text: "Can't undo · edited since", kind: .failed, undoing: nil))
    #expect(day.words == ["Read", "Walk", "Swim", "Nap"])
    await h.model.saveNow().value
    try await turns()
    #expect(await saves(h).count == 1, "no save after the move's")
    day.close()
  }

  /// What he composes is committed before the page is compared: his committed words changed the page, so the `Undo`
  /// is refused and his words are kept and saved.
  @Test func undo_while_a_line_composes_commits_it_first() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let operationId = try move("r", in: day)
    let walk = try day.line("Walk")
    #expect(walk.becomeFirstResponder())
    walk.selectedRange = NSRange(location: (walk.text as NSString).length, length: 0)
    walk.setMarkedText("今", selectedRange: NSRange(location: 1, length: 0))
    #expect(day.editor.isComposing)
    #expect(day.notice?.undoing == operationId, "nothing is reported while he composes")

    try tapUndo(day)

    #expect(!day.editor.isComposing, "the composition was committed")
    #expect(day.notice == Notice(text: "Can't undo · edited since", kind: .failed, undoing: nil))
    #expect(day.words == ["Read", "Walk今", "Swim"])
    try await saveAnswered(h, day, echoing: try #require(day.editor.document), at: 2)
    #expect(words(of: await saves(h).last) == ["Read", "Walk今", "Swim"])
    day.close()
  }

  /// A row's action takes the notice: the move's `Undo` is withdrawn as the action goes.
  @Test func an_action_withdraws_a_move_s_undo() async throws {
    let h = try await harness(lines: walkSwimRead + [row("p", "t1", "Water the plants")])
    let day = try RowScreen(h.model)
    try await settled(day)
    _ = try move("r", in: day)
    let after = try #require(day.editor.document)
    // The action hands the move's save over first; the command itself waits at the server.
    await h.server.add([savedAs(try changes(from: 1, to: 2, pages: [todayPage(document: after)]))])
    await h.server.holdCommands()

    try day.menu("Water the plants", "Not today")

    #expect(day.notice?.undoing == nil)
    #expect(day.screen.screenNotice.offer == nil)
    day.close()
    await h.server.release()
  }

  @Test func another_day_drops_a_move_s_undo() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    _ = try move("r", in: day)
    // Leaving the day sends what he wrote there.
    await h.server.add([
      savedAs(try changes(from: 1, to: 2, pages: [todayPage(document: try #require(day.editor.document))]))
    ])

    day.screen.open(tomorrow)
    try await settled(day)
    #expect(day.words == ["Later"])
    #expect(day.notice == nil)

    day.screen.open(nil)
    try await settled(day)
    #expect(day.words == ["Read", "Walk", "Swim"])
    #expect(day.notice?.undoing == nil)
    #expect(day.screen.screenNotice.offer == nil)
    day.close()
  }

  /// Review of 1f.1, Important 5: the page shown is now another account's, though its words are the move's byte for
  /// byte. Its `Undo` puts nothing back, and is withdrawn rather than left on the notice doing nothing.
  @Test func an_undo_under_another_account_puts_nothing_back_and_withdraws_itself() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let operationId = try move("r", in: day)
    let after = try #require(day.editor.document)
    try await saveAnswered(h, day, echoing: after, at: 2)
    // The engine's copy becomes another account's, its today the very page the move made.
    await h.server.add([
      .workspace(
        .full(
          try copy(
            revision: 3, pages: [todayPage(document: after), page(tomorrow, [line("t", "Later")])],
            tasks: [task("t1", "Water the plants")]), owner: "two"))
    ])
    await h.model.refresh()
    try await soon { h.model.state.owner == "two" }
    try await settled(day)
    #expect(day.words == ["Read", "Walk", "Swim"])
    #expect(day.notice?.undoing == operationId, "the notice still offers Undo")

    try tapUndo(day)

    #expect(day.words == ["Read", "Walk", "Swim"], "nothing put back")
    #expect(day.notice?.undoing == nil, "no Undo left that does nothing")
    #expect(day.screen.screenNotice.offer == nil)
    day.close()
  }

  /// A tick changes a to-do, not the page's words, so it leaves the move's `Undo` offered (the controller's ruling);
  /// the `Undo` still answers by the page's bytes: here the page is still the move's, so it is put back.
  @Test func a_tick_keeps_a_move_s_undo() async throws {
    let h = try await harness(lines: walkSwimRead + [row("p", "t1", "Water the plants")])
    let day = try RowScreen(h.model)
    try await settled(day)
    let operationId = try move("r", in: day)
    let after = try #require(day.editor.document)

    try day.tick("Water the plants")
    try await settled(day)

    #expect(h.status("t1") == .done)
    #expect(day.notice?.undoing == operationId, "the Undo is still offered")
    #expect(day.screen.screenNotice.offer == ScreenNotice.Offer(operationId: operationId, usesSlot: false))
    let ticked = try #require(day.editor.document)
    #expect(ticked.hasSameCodeUnits(as: after), "the page is still the move's")
    try tapUndo(day)
    try await soon { day.notice == nil }
    #expect(day.words == ["Walk", "Swim", "Read", "Water the plants"])
    day.close()
  }

  /// Review of 1f.1, Minor 8: once the move's `Undo` is no longer offered, the screen keeps no copy of the page before
  /// and after it (a row's action took the notice; he went to another day).
  @Test func a_move_s_undo_withdrawn_keeps_no_pages() async throws {
    let h = try await harness(lines: walkSwimRead + [row("p", "t1", "Water the plants")])
    let day = try RowScreen(h.model)
    try await settled(day)
    _ = try move("r", in: day)
    #expect(day.screen.keepsAMove)
    let after = try #require(day.editor.document)
    await h.server.add([savedAs(try changes(from: 1, to: 2, pages: [todayPage(document: after)]))])
    await h.server.holdCommands()

    try day.menu("Water the plants", "Not today")

    #expect(day.screen.screenNotice.offer == nil)
    #expect(!day.screen.keepsAMove, "a row's action took the notice")
    day.close()
    await h.server.release()
  }

  @Test func another_day_keeps_no_pages_of_a_move() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    _ = try move("r", in: day)
    #expect(day.screen.keepsAMove)
    await h.server.add([
      savedAs(try changes(from: 1, to: 2, pages: [todayPage(document: try #require(day.editor.document))]))
    ])

    day.screen.open(tomorrow)
    try await settled(day)

    #expect(day.notice == nil)
    #expect(!day.screen.keepsAMove)
    day.close()
  }

  @Test func a_second_move_withdraws_the_first_s_undo_only() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let first = try move("r", in: day)

    let second = try move("s", in: day, to: MoveTarget(id: "r", place: .before))

    #expect(second != first)
    #expect(day.notice == Notice(text: "Moved 'Swim'", kind: .done, undoing: second))
    #expect(day.screen.screenNotice.offer == ScreenNotice.Offer(operationId: second, usesSlot: false))
    #expect(day.words == ["Swim", "Read", "Walk"])
    // The first's Undo, were it tapped late, does nothing; the second's puts back the second move only.
    day.screen.notice.onUndo?(first)
    #expect(day.words == ["Swim", "Read", "Walk"])
    #expect(day.notice?.undoing == second)
    try tapUndo(day)
    try await soon { day.notice == nil }
    #expect(day.words == ["Read", "Walk", "Swim"])
    day.close()
  }
}
