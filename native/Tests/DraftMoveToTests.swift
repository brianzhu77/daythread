import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadCore
@testable import DaythreadEditor
@testable import DaythreadUI

private typealias World = DraftDecisionFixtures

/// The `Move to` choices of a `Skipped` notice made on Thursday, titled `label`.
private func moveChoices(_ label: String) -> Notice.Choices {
  Notice.Choices(title: "Move to", menu: DayMenu.draftMove(label: label, today: World.today, on: World.today))
}

/// The answer to a `snooze-draft` of `moved` (item ids) to `date` by `operationId`: those items skipped, until `date`,
/// by the move; the others of `skipped` skipped as the skip left them. The slot is the move's.
private func movedAnswer(
  from: Int, _ operationId: String, moved: [String], skipped: [String], to date: String
) throws -> TestServer.Reply {
  let states = Dictionary(uniqueKeysWithValues: skipped.map { ($0, "skipped") })
  let fields = Dictionary(uniqueKeysWithValues: moved.map { ($0, ["until": date, "by": operationId]) })
  return applied(
    try changes(from: from, to: from + 1, pages: [World.draftPage(states, fields: fields)], undo: operationId),
    receipt: World.said(moved.count > 1 ? "Moved \(moved.count) to \(date)" : "Moved to \(date)"))
}

/// §14.5: `Move to` in the `Skipped` notice sends `snooze-draft` with the skip's ticket, says `Moved to …` with an
/// `Undo` that brings `Skipped` back, opens the calendar from the notice, and says the refusals.
@MainActor
@Suite(.serialized) struct DraftMoveToTests {
  /// `i2` skipped with its `xmark`; returns the skip's operation once `Skipped` shows.
  private func skipOne(_ h: Harness, _ day: RowScreen, _ itemId: String = "i2") async throws -> String {
    await h.server.holdCommands()
    day.screen.suggestionTapped(itemId, .skip)
    let operationId = try await World.answerHeld(h) {
      applied(
        try changes(from: 1, to: 2, pages: [World.draftPage([itemId: "skipped"])], undo: $0),
        receipt: World.said("Skipped"))
    }
    try await soon { day.notice != nil }
    return operationId
  }

  /// Every suggestion skipped with `Dismiss`; returns the skip's operation once `Skipped 4` shows.
  private func dismissAll(_ h: Harness, _ day: RowScreen) async throws -> String {
    await h.server.holdCommands()
    day.factsModel.dismissTapped()
    let skipped = Dictionary(uniqueKeysWithValues: World.everyItem.map { ($0, "skipped") })
    let operationId = try await World.answerHeld(h) {
      applied(try changes(from: 1, to: 2, pages: [World.draftPage(skipped)], undo: $0), receipt: World.said("Skipped 4"))
    }
    try await soon { day.notice != nil }
    return operationId
  }

  /// `i2`, skipped, moved to Saturday; returns the move's operation once `Moved to Sat, Nov 28` shows.
  private func movedToSaturday(_ h: Harness, _ day: RowScreen, from revision: Int = 2) async throws -> String {
    await h.server.holdCommands()
    #expect(day.screen.notice.choose("day:2026-11-28@2026-11-26"))
    let operationId = try await World.answerHeld(h) {
      try movedAnswer(from: revision, $0, moved: ["i2"], skipped: ["i2"], to: "2026-11-28")
    }
    try await soon { day.notice?.text.hasPrefix("Moved") == true }
    return operationId
  }

  /// The commands sent after the first `count`.
  private func sentAfter(_ h: Harness, _ count: Int) async -> [JSONValue] {
    Array(await h.server.sent.dropFirst(count))
  }

  private func snoozeDraft(_ itemIds: [String], to date: String, skippedBy: String, seen: String) throws -> JSONValue {
    let ids = itemIds.map { "\"\($0)\"" }.joined(separator: ",")
    return try JSON.parse(
      #"{"type":"snooze-draft","pageId":"day:2026-11-26","itemIds":[\#(ids)],"date":"\#(date)","today":"2026-11-26","skippedBy":"\#(skippedBy)","seen":\#(seen)}"#
    )
  }

  // MARK: What the notice offers

  @Test func move_to_shows_only_when_the_ticket_holds_a_to_do() async throws {
    let h = try await World.harness()
    let day = try RowScreen(h.model)
    try await World.settled(day)
    let skip = try await skipOne(h, day)
    #expect(day.notice?.text == "Skipped")
    let choices = try #require(day.notice?.choices)
    #expect(choices.title == "Move to")
    #expect(choices.menu.title == "Move to")
    #expect(choices.menu.items.map(\.title) == ["Sat 11/28", "Mon 11/30", "Pick date…"])
    #expect(day.notice == Notice(text: "Skipped", kind: .skipped, undoing: skip, choices: moveChoices("Move to")))
    day.close()

    let lone = try await World.harness()
    let bulletDay = try RowScreen(lone.model)
    try await World.settled(bulletDay)
    let bulletSkip = try await skipOne(lone, bulletDay, "i4")
    #expect(bulletDay.notice == Notice(text: "Skipped", kind: .skipped, undoing: bulletSkip), "a line has no day")
    #expect(bulletDay.notice?.choices == nil)
    bulletDay.close()
  }

  @Test func after_dismiss_the_menu_is_titled_for_the_to_dos() async throws {
    let h = try await World.harness()
    let day = try RowScreen(h.model)
    try await World.settled(day)
    _ = try await dismissAll(h, day)
    let menu = try #require(day.notice?.choices?.menu)
    #expect(menu.title == "Move 2 to-dos to")
    #expect(
      menu.items.map(\.spokenName) == [
        "Move 2 to-dos to Sat, Nov 28", "Move 2 to-dos to Mon, Nov 30", "Move 2 to-dos to another day",
      ])
    day.close()
  }

  // MARK: A day chosen

  @Test func a_day_sends_snooze_draft_after_his_words_are_saved_and_says_moved_to() async throws {
    let waits = Waits()
    let h = try await World.harness()
    let day = try RowScreen(h.model, noticeSleep: { try await waits.wait($0) })
    try await World.settled(day)
    let skip = try await skipOne(h, day)
    let before = await h.server.sent.count

    await h.server.add([savedAs(try changes(from: 2, to: 3, pages: [World.todayPage(walk: "Walk!")]))])
    await h.server.holdCommands()
    try day.type("!", atEndOf: "Walk")
    #expect(day.screen.notice.choose("day:2026-11-28@2026-11-26"))
    #expect(day.notice == nil, "the notice goes at once")
    #expect(day.editor.actingRow == nil, "nothing on the page is dimmed")
    #expect(day.editor.pausesRowActions)
    #expect(!day.factsModel.enabled)

    let move = try await World.answerHeld(h) {
      try movedAnswer(from: 3, $0, moved: ["i2"], skipped: ["i2"], to: "2026-11-28")
    }
    try await soon { day.notice != nil }

    let sent = await sentAfter(h, before)
    #expect(sent.map { World.type(of: $0) } == ["save-editor", "snooze-draft"])
    let saved = words(of: sent.first?.objectValue?["document"]?.stringValue)
    #expect(saved.contains("Walk!"))
    #expect(sent.last == (try snoozeDraft(["i2"], to: "2026-11-28", skippedBy: skip, seen: #"{"i2":"2026-11-25"}"#)))
    #expect(day.notice == Notice(text: "Moved to Sat, Nov 28", kind: .done, undoing: move))
    try await eventually { await waits.requested == [.seconds(10), .seconds(8)] }
    day.close()
  }

  @Test func a_partial_move_says_how_many_changed_elsewhere() async throws {
    for (moved, expected) in [(["i1"], "Moved to Mon, Nov 30 · 1 changed elsewhere"), (["i1", "i2"], "Moved 2 to Mon, Nov 30")] {
      let h = try await World.harness()
      let day = try RowScreen(h.model)
      try await World.settled(day)
      _ = try await dismissAll(h, day)

      await h.server.holdCommands()
      #expect(day.screen.notice.choose("day:2026-11-30@2026-11-26"))
      let move = try await World.answerHeld(h) {
        try movedAnswer(from: 2, $0, moved: moved, skipped: World.everyItem, to: "2026-11-30")
      }
      try await soon { day.notice != nil }
      #expect(day.notice == Notice(text: expected, kind: .done, undoing: move), "\(moved)")
      day.close()
    }
  }

  // MARK: Its Undo

  @Test func its_undo_brings_skipped_back_and_that_undo_reopens() async throws {
    let waits = Waits()
    let h = try await World.harness()
    let day = try RowScreen(h.model, noticeSleep: { try await waits.wait($0) })
    try await World.settled(day)
    let skip = try await skipOne(h, day)
    let move = try await movedToSaturday(h, day)

    await h.server.add([applied(try changes(from: 3, to: 4, pages: [World.draftPage(["i2": "skipped"])]))])
    try day.undo()
    try await soon { day.notice?.kind == .skipped }
    #expect(await h.server.sent.last == Command.undo(targetOperationId: move))
    #expect(day.notice == Notice(text: "Skipped", kind: .skipped, undoing: skip, choices: moveChoices("Move to")))
    try await eventually { await waits.requested == [.seconds(10), .seconds(8), .seconds(10)] }

    await h.server.add([applied(try changes(from: 4, to: 5, pages: [World.draftPage()]), receipt: World.said("Undone"))])
    try day.undo()
    try await soon { day.notice?.text == "Undone" }
    let reopen = try JSON.parse(
      #"{"type":"reopen-draft","pageId":"day:2026-11-26","itemIds":["i2"],"skippedBy":"\#(skip)","seen":{"i2":"2026-11-25"}}"#
    )
    #expect(await h.server.sent.last == reopen)
    #expect(day.notice == Notice(text: "Undone", kind: .undone, undoing: nil))
    day.close()
  }

  @Test func a_refused_undo_says_cant_undo_edited_since() async throws {
    let h = try await World.harness()
    let day = try RowScreen(h.model)
    try await World.settled(day)
    _ = try await skipOne(h, day)
    _ = try await movedToSaturday(h, day)

    await h.server.add([
      .outcome(.refused(message: "Cannot undo after later changes; current values kept", owner: "one")),
      .workspace(.unchanged(revision: 3, owner: "one")),
    ])
    try day.undo()
    try await soon { day.notice?.text.hasPrefix("Moved") == false }
    #expect(day.notice == Notice(text: "Can't undo · edited since", kind: .failed, undoing: nil))
    try await turns()
    #expect(day.notice?.kind != .skipped, "no Skipped")
    day.close()
  }

  @Test func the_moved_notices_undo_holds_the_undo_slot() async throws {
    let h = try await World.harness()
    let day = try RowScreen(h.model)
    try await World.settled(day)
    _ = try await skipOne(h, day)
    #expect(!h.model.holdsUndoSlot, "a skip's notice holds no slot")
    let move = try await movedToSaturday(h, day)
    #expect(day.notice?.undoing == move)
    #expect(h.model.holdsUndoSlot, "Moved to offers the Undo the slot holds")

    await h.server.add([applied(try changes(from: 3, to: 4, pages: [World.draftPage(["i2": "skipped"])]))])
    try day.undo()
    try await soon { day.notice?.kind == .skipped }
    #expect(!h.model.holdsUndoSlot, "the Skipped notice brought back holds no slot")
    day.close()
  }

  @Test func withdrawn_when_he_types_the_move_stands() async throws {
    let h = try await World.harness()
    let day = try RowScreen(h.model)
    try await World.settled(day)
    _ = try await skipOne(h, day)
    let move = try await movedToSaturday(h, day)
    #expect(day.notice?.undoing == move)
    let before = await h.server.sent.count

    await h.server.add([savedAs(try changes(from: 3, to: 4, pages: [World.todayPage(walk: "Walk!")]))])
    try day.type("!", atEndOf: "Walk")
    try await soon { day.notice?.undoing == nil }
    #expect(day.notice == Notice(text: "Moved to Sat, Nov 28", kind: .done, undoing: nil), "the words stay")
    // The harness's save never comes by itself: his words are sent now.
    h.model.saveNow()
    try await eventually { await sentAfter(h, before).contains { World.type(of: $0) == "save-editor" } }
    try await turns()
    #expect(await sentAfter(h, before).map { World.type(of: $0) } == ["save-editor"], "nothing but his save")
    #expect(day.notice?.kind != .skipped, "no Skipped comes back")
    day.close()
  }

  // MARK: Refusals

  @Test func each_refusal_says_its_words_and_brings_nothing_back() async throws {
    let refusals = [
      ("Pick a later day", "Not moved · pick a later day"),
      ("Nothing to move", "Not moved · changed elsewhere"),
      ("Changed elsewhere since; nothing moved", "Not moved · changed elsewhere"),
      ("No draft for this day", "Not moved · changed elsewhere"),
      ("Not a day page", "Not moved · changed elsewhere"),
      (nil, "Not done · your text is kept"),
    ]
    for (reason, text) in refusals {
      let waits = Waits()
      let h = try await World.harness()
      let day = try RowScreen(h.model, noticeSleep: { try await waits.wait($0) })
      try await World.settled(day)
      _ = try await skipOne(h, day)
      // No reason: no reply, the server cannot be reached.
      if let reason {
        await h.server.add([
          .outcome(.refused(message: reason, owner: "one")), .workspace(.unchanged(revision: 2, owner: "one")),
        ])
      }
      #expect(day.screen.notice.choose("day:2026-11-28@2026-11-26"))
      try await soon { day.notice != nil }
      #expect(day.notice == Notice(text: text, kind: .failed, undoing: nil), "\(reason ?? "unreachable")")
      try await eventually { await waits.requested == [.seconds(10), .seconds(6)] }
      #expect(day.factsModel.enabled)
      day.close()
    }
  }

  // MARK: One action at a time

  @Test func move_to_leaves_with_undo_when_another_action_starts() async throws {
    let h = try await World.harness()
    let day = try RowScreen(h.model)
    try await World.settled(day)
    _ = try await skipOne(h, day)
    #expect(day.notice?.choices != nil)
    let before = await h.server.sent.count

    await h.server.holdCommands()
    day.screen.suggestionTapped("i1", .apply)
    try await World.held(h)
    #expect(day.notice?.choices == nil)
    #expect(day.notice?.undoing == nil)
    #expect(!day.screen.notice.choose("day:2026-11-28@2026-11-26"))
    try await turns()
    #expect(await sentAfter(h, before) == [try World.applyDraft(["i1"])], "nothing but the apply")

    await h.server.add([
      applied(
        try changes(
          from: 2, to: 3,
          pages: [World.todayPage(slot: World.filledSlot), World.draftPage(["i1": "applied", "i2": "skipped"])]),
        receipt: World.said("Applied"))
    ])
    await h.server.release()
    try await soon { day.notice?.text == "Applied" }
    day.close()
  }

  // MARK: The calendar

  /// `Pick date…` of the notice's menu; returns the calendar once it is presented.
  private func pickDate(_ day: RowScreen) async throws -> DayPickerViewController {
    #expect(day.screen.notice.choose("pick@2026-11-26"))
    try await soon { day.screen.presentedViewController != nil }
    let calendar = try #require(day.screen.presentedViewController as? DayPickerViewController)
    calendar.loadViewIfNeeded()
    return calendar
  }

  private func selection(of calendar: DayPickerViewController) throws -> UICalendarSelectionSingleDate {
    try #require(calendar.calendarView.selectionBehavior as? UICalendarSelectionSingleDate)
  }

  @Test func pick_date_opens_the_calendar_from_move_to_with_nothing_selected_and_tomorrow_first() async throws {
    let h = try await World.harness()
    let day = try RowScreen(h.model)
    try await World.settled(day)
    _ = try await skipOne(h, day)
    let before = await h.server.sent.count
    let moveToButton = try #require(day.screen.notice.choicesButton)

    let calendar = try await pickDate(day)
    let single = try selection(of: calendar)
    #expect(single.selectedDate == nil, "nothing selected")
    #expect(!calendar.dateSelection(single, canSelectDate: DateComponents(year: 2026, month: 11, day: 26)))
    #expect(calendar.dateSelection(single, canSelectDate: DateComponents(year: 2026, month: 11, day: 27)))
    let popover = try #require(calendar.popoverPresentationController)
    // The notice view stays in the window when the notice and its button go; the button's rect is taken into it.
    #expect(popover.sourceView === day.screen.notice, "anchored in the notice view")
    #expect(popover.sourceRect == moveToButton.convert(moveToButton.bounds, to: day.screen.notice), "at Move to")
    #expect(await h.server.sent.count == before, "opening it sends nothing")
    #expect(day.notice?.kind == .skipped, "the notice still shows")
    day.close()
  }

  @Test func a_day_picked_in_the_calendar_is_sent_after_its_dismissal_even_when_the_notice_has_gone() async throws {
    let waits = Waits()
    let h = try await World.harness()
    let day = try RowScreen(h.model, noticeSleep: { try await waits.wait($0) })
    try await World.settled(day)
    let skip = try await skipOne(h, day)
    let calendar = try await pickDate(day)
    try await eventually { await waits.requested == [.seconds(10)] }
    await waits.release(0)
    try await soon { day.notice == nil }

    await h.server.holdCommands()
    calendar.dateSelection(try selection(of: calendar), didSelectDate: DateComponents(year: 2026, month: 12, day: 2))
    try await soon { day.screen.presentedViewController == nil }
    let move = try await World.answerHeld(h) {
      try movedAnswer(from: 2, $0, moved: ["i2"], skipped: ["i2"], to: "2026-12-02")
    }
    try await soon { day.notice != nil }
    #expect(
      await h.server.sent.last == (try snoozeDraft(["i2"], to: "2026-12-02", skippedBy: skip, seen: #"{"i2":"2026-11-25"}"#)))
    #expect(day.notice == Notice(text: "Moved to Wed, Dec 2", kind: .done, undoing: move))
    day.close()
  }

  @Test func a_cancelled_calendar_shows_the_same_notice_again_for_ten_seconds() async throws {
    let waits = Waits()
    let h = try await World.harness()
    let day = try RowScreen(h.model, noticeSleep: { try await waits.wait($0) })
    try await World.settled(day)
    let skip = try await skipOne(h, day)
    let calendar = try await pickDate(day)
    try await eventually { await waits.requested == [.seconds(10)] }
    await waits.release(0)
    try await soon { day.notice == nil }

    let presentation = try #require(calendar.presentationController)
    calendar.dismiss(animated: false)
    calendar.presentationControllerDidDismiss(presentation)
    try await soon { day.notice != nil }
    #expect(day.notice == Notice(text: "Skipped", kind: .skipped, undoing: skip, choices: moveChoices("Move to")))
    try await eventually { await waits.requested == [.seconds(10), .seconds(10)] }

    await h.server.add([applied(try changes(from: 2, to: 3, pages: [World.draftPage()]), receipt: World.said("Undone"))])
    try day.undo()
    try await soon { day.notice?.text == "Undone" }
    #expect(await h.server.sent.last.flatMap { World.type(of: $0) } == "reopen-draft")
    day.close()
  }

  @Test func at_midnight_the_notice_goes_and_a_calendar_left_open_sends_nothing() async throws {
    for ending in ["picked", "cancelled"] {
      let clock = World.thursday
      let h = try await World.harness(clock: clock)
      let day = try RowScreen(h.model)
      try await World.settled(day)
      _ = try await skipOne(h, day)
      let calendar = try await pickDate(day)

      clock.date = World.thursdayNoon.addingTimeInterval(86_400)
      h.model.checkToday()
      try await soon { h.model.today == World.tomorrow }
      day.drawn()
      try await soon { day.notice == nil }

      if ending == "picked" {
        calendar.dateSelection(
          try selection(of: calendar), didSelectDate: DateComponents(year: 2026, month: 11, day: 30))
        try await soon { day.screen.presentedViewController == nil }
        try await soon { day.notice != nil }
        #expect(day.notice == Notice(text: "Not done · your text is kept", kind: .failed, undoing: nil))
      } else {
        let presentation = try #require(calendar.presentationController)
        calendar.dismiss(animated: false)
        calendar.presentationControllerDidDismiss(presentation)
        try await turns()
        #expect(day.notice == nil, "no notice of yesterday's skip on today's screen")
      }
      #expect(await h.server.sent.allSatisfy { World.type(of: $0) != "snooze-draft" }, "\(ending): nothing sent")
      day.close()
    }
  }

  @Test func the_calendars_anchor_stays_in_the_window_after_the_notice_has_gone() async throws {
    let waits = Waits()
    let h = try await World.harness()
    let day = try RowScreen(h.model, noticeSleep: { try await waits.wait($0) })
    try await World.settled(day)
    _ = try await skipOne(h, day)
    let moveToButton = try #require(day.screen.notice.choicesButton)
    let calendar = try await pickDate(day)
    try await eventually { await waits.requested == [.seconds(10)] }
    await waits.release(0)
    try await soon { day.notice == nil }
    // The fade has ended: the button's view has left its place.
    try await soon { moveToButton.superview == nil }

    let popover = try #require(calendar.popoverPresentationController)
    #expect(popover.sourceView?.window != nil, "the popover's source is still on screen")
    day.close()
  }

  @Test func a_calendar_cancelled_while_skipped_still_shows_gives_it_ten_seconds_again() async throws {
    let waits = Waits()
    let h = try await World.harness()
    let day = try RowScreen(h.model, noticeSleep: { try await waits.wait($0) })
    try await World.settled(day)
    let skip = try await skipOne(h, day)
    let calendar = try await pickDate(day)
    try await eventually { await waits.requested == [.seconds(10)] }
    #expect(day.notice?.kind == .skipped, "still showing")

    let presentation = try #require(calendar.presentationController)
    calendar.dismiss(animated: false)
    calendar.presentationControllerDidDismiss(presentation)
    try await eventually { await waits.requested == [.seconds(10), .seconds(10)] }
    #expect(day.notice == Notice(text: "Skipped", kind: .skipped, undoing: skip, choices: moveChoices("Move to")))
    #expect(day.screen.notice.choicesButton != nil, "Move to")
    try day.undo()
    try await soon { day.notice?.kind != .skipped }
    #expect(await h.server.sent.last.flatMap { World.type(of: $0) } == "reopen-draft", "and its Undo")
    day.close()
  }

  /// A day chosen while a sheet is up (a row's `More`) cannot be sent: it says so.
  @Test func a_day_chosen_while_something_is_presented_says_not_done() async throws {
    let h = try await World.harness()
    let day = try RowScreen(h.model)
    try await World.settled(day)
    _ = try await skipOne(h, day)
    try day.swipe("Water the plants", "More")
    try await soon { day.screen.presentedViewController != nil }

    #expect(day.screen.notice.choose("day:2026-11-28@2026-11-26"))
    try await soon { day.notice?.kind == .failed }
    #expect(day.notice == Notice(text: "Not done · your text is kept", kind: .failed, undoing: nil))
    try await turns()
    #expect(await h.server.sent.allSatisfy { World.type(of: $0) != "snooze-draft" })
    day.close()
  }

  /// The state that holds the move's answer has no copy: nothing can be read of what moved, so it says not done.
  @Test func a_move_whose_answer_holds_no_copy_says_not_done() async throws {
    let relay = StateRelay()
    let h = try await World.harness(relay: relay)
    let day = try RowScreen(h.model)
    try await World.settled(day)
    _ = try await skipOne(h, day)

    await h.server.holdCommands()
    #expect(day.screen.notice.choose("day:2026-11-28@2026-11-26"))
    try await World.answerHeld(h) { operationId in
      relay.hold()
      return try movedAnswer(from: 2, operationId, moved: ["i2"], skipped: ["i2"], to: "2026-11-28")
    }
    await h.engine.settled()
    try await soon { !relay.kept.isEmpty }
    relay.changeKept { $0.workspace = nil }
    relay.release()
    try await soon { day.notice != nil }
    #expect(day.notice == Notice(text: "Not done · your text is kept", kind: .failed, undoing: nil))
    day.close()
  }

  /// The account changed while the calendar was up (`World.accountChanged`): a day picked, or the calendar cancelled,
  /// does nothing on the other account's screen: its notice stays, nothing is held, nothing is sent.
  @Test func after_the_account_changed_the_calendar_does_nothing() async throws {
    for ending in ["picked", "cancelled"] {
      let h = try await World.harness()
      let day = try RowScreen(h.model)
      try await World.settled(day)
      _ = try await skipOne(h, day)
      let calendar = try await pickDate(day)
      try await World.accountChanged(h, to: [World.todayPage(), World.draftPage()])
      try await World.settled(day)
      // A notice of the account shown now, which the other account's calendar must leave alone.
      let theirs = Notice(text: "Added", kind: .done, undoing: nil)
      day.screen.notice.show(theirs)
      let before = await h.server.sent.count

      if ending == "picked" {
        calendar.dateSelection(
          try selection(of: calendar), didSelectDate: DateComponents(year: 2026, month: 12, day: 2))
      } else {
        let presentation = try #require(calendar.presentationController)
        calendar.dismiss(animated: false)
        calendar.presentationControllerDidDismiss(presentation)
      }
      try await soon { day.screen.presentedViewController == nil }
      try await turns()
      #expect(day.notice == theirs, "\(ending): their notice stays")
      #expect(!day.editor.pausesRowActions && day.factsModel.enabled, "\(ending): nothing held")
      #expect(await h.server.sent.count == before, "\(ending): nothing sent")
      day.close()
    }
  }

  @Test func a_menu_made_yesterday_sends_nothing() async throws {
    let h = try await World.harness()
    let day = try RowScreen(h.model)
    try await World.settled(day)
    let skip = try await skipOne(h, day)

    let yesterdays = DayMenu.draftMove(label: "Move to", today: World.yesterday, on: World.yesterday)
    let yesterdaysDay = try #require(yesterdays.items.first { $0.choice != .pick })
    day.screen.notice.onChoose?(skip, yesterdaysDay)
    try await soon { day.notice?.kind == .failed }
    #expect(day.notice == Notice(text: "Not done · your text is kept", kind: .failed, undoing: nil))
    try await turns()
    #expect(await h.server.sent.allSatisfy { World.type(of: $0) != "snooze-draft" })
    day.close()
  }
}
